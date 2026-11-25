class_name CardCache
extends RefCounted
## Card pictures (scans, HD scans and composed randomized faces) for Backend.texture(): loaded off the main thread and
## kept within a memory budget.
##
## A request returns at once a CanvasTexture that stays the same object for that path: until its picture is loaded it
## shows one shared transparent placeholder (the screen's own frame or slot shows through, never another card), then
## its picture is swapped in. Decoding and mip levels are made on WorkerThreadPool (at most WORKERS at a time); the
## upload to the GPU happens on the main thread, at most UPLOADS per frame. Screens are redrawn after a frame with
## uploads. Pictures are mipmapped and drawn through their mip levels (the CanvasTexture's own filter), so a small card
## on the board stays clean.
##
## Every request ends ready: with its picture, or with a fallback and one warning — an HD scan that cannot be read
## falls back to the game's own scan, a randomized face that cannot be made to its art donor's scan, and anything
## still not loaded after TIMEOUT_MSEC (or with nothing left to try) to the card back. A late picture still replaces a
## fallback. So no wait on a card picture (the pack theatre's flips) can hang.
##
## The most recently used pictures stay up to BUDGET bytes (least recently used dropped first, never one drawn this
## frame or the last). A dropped one a screen still holds is found again through its weak ref instead of being loaded
## twice, and counts toward the budget while it is held. Composed faces live here too: they are composed once to a disk
## cache (RandomCardFace, FaceDisk) and reloaded from it like a scan when they come back.

## Uploaded bytes (RGBA with mip levels: ~2.8 MB a 600x875 scan): a deck editor page (56 cards) and the next one fit.
const BUDGET := 256 * 1024 * 1024
const WORKERS := 4
const UPLOADS := 3
const TIMEOUT_MSEC := 10000

## path -> CanvasTexture, least recently used first
var _cards := {}
## path -> bytes counted for it
var _bytes := {}
var _total := 0
## path -> the frame it was last asked for: what a screen drew this frame or the last is never dropped
var _seen := {}
## path -> WeakRef of a dropped CanvasTexture
var _dropped := {}
## paths waiting for a worker, most urgent first
var _queue: Array[String] = []
## path -> {task, job}; the job dictionary ({file, gen, fail, img}) is the worker's until its task is done
var _jobs := {}
## path -> generation: a result made for an older one (the face was redone meanwhile) is dropped
var _gen := {}
## path -> files still to try when the current one cannot be read
var _alt := {}
## path -> msec of the request, while it is not ready
var _asked := {}
## [path, Image, CanvasTexture, generation] decoded, waiting for their upload
var _done: Array = []
var _placeholder: Texture2D
var _closed := false
## Probe fault hook: a file whose path contains one of these is read as broken.
var fault: Array = []
## Decode jobs started this session (probe check: bounded per card, never per frame).
var decodes := 0

## The picture of `rel` (a card scan path or "random-cards/<id>.png"); null when the card has no picture file.
func get_texture(rel: String) -> Texture2D:
	_seen[rel] = Engine.get_process_frames()
	if _cards.has(rel):
		var hit: Texture2D = _cards[rel]
		_cards.erase(rel)
		_cards[rel] = hit
		if (not hit.has_meta("ready") or hit.has_meta("fallback")) and not hit.has_meta("failed") and not _jobs.has(rel) and not _closed:
			# Still loading, or showing a fallback after a timeout: (re)queued at the front, so it upgrades when it
			# arrives.
			_queue.erase(rel)
			_queue.push_front(rel)
		return hit
	var held = _dropped[rel].get_ref() if _dropped.has(rel) else null
	_dropped.erase(rel)
	if held is CanvasTexture:
		_cards[rel] = held
		_count(rel, held)
		if not held.has_meta("ready") and not _jobs.has(rel):
			_queue.push_front(rel)
		return held
	if not rel.begins_with("random-cards/") and not FileAccess.file_exists(Backend.asset(rel)):
		return null
	var c := CanvasTexture.new()
	c.diffuse_texture = placeholder()
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cards[rel] = c
	_asked[rel] = Time.get_ticks_msec()
	_alt[rel] = _alternatives(rel)
	_queue.push_front(rel)
	return c

## Whether `rel`'s picture is on screen (loaded, or its fallback); asking requests it.
func is_ready(rel: String) -> bool:
	var t := get_texture(rel)
	return t == null or t.has_meta("ready")

## Loads these pictures ahead of display (the next deck page, a pack's pulls), behind every direct request.
func prefetch(paths: Array) -> void:
	for p in paths:
		var rel := str(p)
		if rel == "" or _cards.has(rel):
			continue
		var t := get_texture(rel)
		if t and _queue.has(rel):
			_queue.erase(rel)
			_queue.append(rel)

## A composed face is ready (`img` mipmapped): shown at once where its texture exists; a decode of an older file still
## in flight is dropped.
func face_ready(rel: String, img: Image) -> void:
	_gen[rel] = int(_gen.get(rel, 0)) + 1
	var c = _live(rel)
	if c is CanvasTexture:
		_queue.erase(rel)
		_done.append([rel, img, c, _gen[rel]])

## A face could not be made: its fallback (`files` to try, then the card back) is shown, with `why` warned once.
func face_failed(rel: String, files: Array, why: String) -> void:
	var c = _live(rel)
	if not c is CanvasTexture:
		return
	if not c.has_meta("warned"):
		push_warning("Card picture %s: %s; showing a fallback" % [rel, why])
		c.set_meta("warned", true)
	c.set_meta("failed", true)
	_alt[rel] = files.duplicate()
	if not _next(rel, c):
		_give_up(rel, c, why)

## Every composed face is dropped (another run).
func forget_faces() -> void:
	for rel in _cards.keys():
		if str(rel).begins_with("random-cards/"):
			_uncount(rel)
			_cards.erase(rel)
			_queue.erase(rel)
			_asked.erase(rel)
			_gen[rel] = int(_gen.get(rel, 0)) + 1
	for rel in _dropped.keys():
		if str(rel).begins_with("random-cards/"):
			_dropped.erase(rel)

## [pictures kept or held, bytes counted]: what the cache keeps plus what screens still hold after it dropped it.
func stats() -> Array:
	var held := _held()
	return [_cards.size() + held[0], _total + held[1]]

## One frame: finished decodes are uploaded (UPLOADS at most), late requests fall back, free workers take the next
## paths. Nothing new starts once the game is closing (drain()).
func tick(tree: SceneTree) -> void:
	if _closed:
		return
	for rel in _jobs.keys():
		var entry: Dictionary = _jobs[rel]
		if not WorkerThreadPool.is_task_completed(entry.task):
			continue
		WorkerThreadPool.wait_for_task_completion(entry.task)
		_jobs.erase(rel)
		var job: Dictionary = entry.job
		if job.gen != int(_gen.get(rel, 0)):
			continue
		if job.img:
			_done.append([rel, job.img, entry.tex, job.gen])
		else:
			_failed(rel, entry.tex, job.file)
	var uploaded := 0
	while not _done.is_empty() and uploaded < UPLOADS:
		var d: Array = _done.pop_front()
		if d[3] != int(_gen.get(d[0], 0)):
			continue
		var c: CanvasTexture = d[2]
		c.diffuse_texture = ImageTexture.create_from_image(d[1])
		c.set_meta("ready", true)
		c.remove_meta("fallback")
		c.remove_meta("failed")
		c.set_meta("bytes", (d[1] as Image).get_data_size())
		_asked.erase(d[0])
		if _cards.get(d[0]) == c:
			_uncount(d[0])
			_count(d[0], c)
		uploaded += 1
	var now := Time.get_ticks_msec()
	for rel in _asked.keys():
		if now - int(_asked[rel]) > TIMEOUT_MSEC:
			var c = _live(rel)
			if c is CanvasTexture and not c.has_meta("ready"):
				_give_up(rel, c, "not loaded within %d s" % (TIMEOUT_MSEC / 1000), true)
				uploaded += 1
			_asked.erase(rel)
	if uploaded > 0:
		_evict()
		if tree:
			tree.root.propagate_call("queue_redraw")
	var later: Array[String] = []
	while _jobs.size() < WORKERS and not _queue.is_empty():
		var rel: String = _queue.pop_front()
		var c = _cards.get(rel)
		if c == null or (c.has_meta("ready") and not c.has_meta("fallback")) or c.has_meta("failed"):
			continue
		if _jobs.has(rel):
			later.append(rel)
			continue
		var file := _file(rel)
		if file == "":
			# A face not composed yet: face_ready() brings it (made again if it was dropped unsaved); one whose
			# attempts all failed shows its fallback now.
			var id := int(rel.get_file().get_basename())
			var failure: Dictionary = Game.faces().failure(id)
			if not failure.is_empty():
				face_failed(rel, [], failure.why)
			else:
				Game.faces().ensure(id)
			continue
		_start(rel, c, file)
	_queue.append_array(later)

## The game is closing: no new jobs, every running one waited for.
func drain() -> void:
	_closed = true
	for rel in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[rel].task)
	_jobs.clear()
	_queue.clear()

func placeholder() -> Texture2D:
	if _placeholder == null:
		var img := Image.create(60, 88, false, Image.FORMAT_RGBA8)
		_placeholder = ImageTexture.create_from_image(img)
	return _placeholder

func _start(rel: String, c: CanvasTexture, file: String) -> void:
	if _closed:
		return
	decodes += 1
	var fail := false
	for f in fault:
		fail = fail or file.contains(str(f))
	var job := {"file": file, "gen": int(_gen.get(rel, 0)), "fail": fail, "img": null}
	var task := WorkerThreadPool.add_task(_decode.bind(job), false, "card picture")
	_jobs[rel] = {"task": task, "job": job, "tex": c}

## Worker thread: decode, RGBA (the GPU's format: no conversion left for the upload) and mip levels.
static func _decode(job: Dictionary) -> void:
	if job.fail:
		return
	var img := Image.load_from_file(job.file)
	if img and not img.is_empty():
		img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		job.img = img

## A file could not be read: a face's saved file is made again (RandomCardFace); otherwise the next fallback file, or
## the card back.
func _failed(rel: String, c: CanvasTexture, file: String) -> void:
	if rel.begins_with("random-cards/") and _alt.get(rel, []).is_empty() and not c.has_meta("warned"):
		Game.faces().disk_failed(int(rel.get_file().get_basename()), file)
		return
	if not c.has_meta("warned"):
		push_warning("Card picture %s: %s could not be read; showing a fallback" % [rel, file])
		c.set_meta("warned", true)
	if not _next(rel, c):
		_give_up(rel, c, "nothing left to try")

## Starts the next fallback file of `rel` (true while a job for it is still running: its result decides); false when
## none is left.
func _next(rel: String, c: CanvasTexture) -> bool:
	if _jobs.has(rel):
		return true
	var files: Array = _alt.get(rel, [])
	while not files.is_empty() and not _closed:
		var file: String = files.pop_front()
		if FileAccess.file_exists(file):
			_start(rel, c, file)
			return true
	return false

## The card back, shown as `rel`'s picture (ready; a later picture still replaces it).
## `retry`: a timeout (the request stays queued and upgrades when its picture arrives); any other cause is final
## ("failed": never queued again, so a broken file is not decoded again every frame).
func _give_up(rel: String, c: CanvasTexture, why: String, retry: bool = false) -> void:
	if not retry:
		c.set_meta("failed", true)
	if not c.has_meta("warned"):
		push_warning("Card picture %s: %s; showing the card back" % [rel, why])
		c.set_meta("warned", true)
	var back: Texture2D = Backend.texture("assets/card-back.jpg")
	c.diffuse_texture = back.diffuse_texture if back is CanvasTexture else back
	c.set_meta("ready", true)
	c.set_meta("fallback", true)
	_asked.erase(rel)

## The files tried after `rel`'s own: an HD scan falls back to the game's 288x420 scan.
func _alternatives(rel: String) -> Array:
	if rel.begins_with("handheld/assets/cards-hd/"):
		return [Backend.asset("assets/cards/" + rel.get_file())]
	return []

func _live(rel: String) -> Variant:
	var c = _cards.get(rel)
	if c == null and _dropped.has(rel):
		c = _dropped[rel].get_ref()
	return c

func _file(rel: String) -> String:
	if rel.begins_with("random-cards/"):
		return Game.faces().disk_file(int(rel.get_file().get_basename()))
	return Backend.asset(rel)

func _count(rel: String, c: Texture2D) -> void:
	var b := int(c.get_meta("bytes", 0))
	_bytes[rel] = b
	_total += b

func _uncount(rel: String) -> void:
	_total -= int(_bytes.get(rel, 0))
	_bytes.erase(rel)

## [count, bytes] of dropped pictures a screen still holds.
func _held() -> Array:
	var n := 0
	var b := 0
	for k in _dropped:
		var t = _dropped[k].get_ref()
		if t is Texture2D:
			n += 1
			b += int(t.get_meta("bytes", 0))
	return [n, b]

## Least recently used first, never one drawn this frame or the last (a page of more cards than the budget holds
## stays whole while it is on screen). Pictures still held after being dropped count toward the budget.
func _evict() -> void:
	if _dropped.size() > 256:
		for k in _dropped.keys():
			if _dropped[k].get_ref() == null:
				_dropped.erase(k)
	var now := Engine.get_process_frames()
	var total: int = _total + _held()[1]
	for old in _cards.keys():
		if total <= BUDGET:
			break
		if int(_seen.get(old, 0)) >= now - 1:
			continue
		var gone: Texture2D = _cards[old]
		total -= int(_bytes.get(old, 0))
		_cards.erase(old)
		_uncount(old)
		_queue.erase(old)
		_seen.erase(old)
		_dropped[old] = weakref(gone)
		if gone.get_reference_count() > 1:
			total += int(gone.get_meta("bytes", 0))
