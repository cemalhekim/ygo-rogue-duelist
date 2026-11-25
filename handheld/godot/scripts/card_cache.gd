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
## The most recently used pictures stay up to BUDGET bytes (least recently used dropped first, never one drawn this
## frame or the last). A dropped one a screen
## still holds is found again through its weak ref instead of being loaded twice. Composed faces live here too: they
## are composed once to a disk cache (RandomCardFace) and reloaded from it like a scan when they come back.

## Uploaded bytes (RGBA with mip levels: ~2.8 MB a 600x875 scan): a deck editor page (56 cards) and the next one fit,
## with room for the previous one's first rows.
const BUDGET := 256 * 1024 * 1024
const WORKERS := 4
const UPLOADS := 3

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
## path -> {task, file, img, tex}
var _jobs := {}
## [path, Image, CanvasTexture] decoded, waiting for their upload
var _done: Array = []
var _placeholder: Texture2D

## The picture of `rel` (a card scan path or "random-cards/<id>.png"); null when the card has no picture file.
func get_texture(rel: String) -> Texture2D:
	_seen[rel] = Engine.get_process_frames()
	if _cards.has(rel):
		var hit: Texture2D = _cards[rel]
		_cards.erase(rel)
		_cards[rel] = hit
		if not hit.has_meta("ready") and _queue.has(rel):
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
	_queue.push_front(rel)
	return c

## Whether `rel`'s picture is on screen-ready (loaded and uploaded); asking requests it.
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

## A composed face is ready (`img` mipmapped): shown at once where its texture exists.
func face_ready(rel: String, img: Image) -> void:
	var c = _cards.get(rel)
	if c == null and _dropped.has(rel):
		c = _dropped[rel].get_ref()
	if c is CanvasTexture:
		_queue.erase(rel)
		_done.append([rel, img, c])

## Every composed face is dropped (another run).
func forget_faces() -> void:
	for rel in _cards.keys():
		if str(rel).begins_with("random-cards/"):
			_uncount(rel)
			_cards.erase(rel)
			_queue.erase(rel)
	for rel in _dropped.keys():
		if str(rel).begins_with("random-cards/"):
			_dropped.erase(rel)

## [pictures kept, bytes counted]
func stats() -> Array:
	return [_cards.size(), _total]

## One frame: finished decodes are uploaded (UPLOADS at most), free workers take the next paths.
func tick(tree: SceneTree) -> void:
	for rel in _jobs.keys():
		var job: Dictionary = _jobs[rel]
		if WorkerThreadPool.is_task_completed(job.task):
			WorkerThreadPool.wait_for_task_completion(job.task)
			_jobs.erase(rel)
			if job.img:
				_done.append([rel, job.img, job.tex])
	var uploaded := 0
	while not _done.is_empty() and uploaded < UPLOADS:
		var d: Array = _done.pop_front()
		var c: CanvasTexture = d[2]
		c.diffuse_texture = ImageTexture.create_from_image(d[1])
		c.set_meta("ready", true)
		c.set_meta("bytes", (d[1] as Image).get_data_size())
		if _cards.get(d[0]) == c:
			_uncount(d[0])
			_count(d[0], c)
		uploaded += 1
	if uploaded > 0:
		_evict()
		if tree:
			tree.root.propagate_call("queue_redraw")
	while _jobs.size() < WORKERS and not _queue.is_empty():
		var rel: String = _queue.pop_front()
		var c = _cards.get(rel)
		if c == null or c.has_meta("ready") or _jobs.has(rel):
			continue
		var file := _file(rel)
		if file == "":
			continue  # a face not composed yet: face_ready() brings it
		var job := {"file": file, "img": null, "tex": c}
		job.task = WorkerThreadPool.add_task(_decode.bind(job), false, "card picture")
		_jobs[rel] = job

## Waits for every worker (the game is closing).
func drain() -> void:
	for rel in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[rel].task)
	_jobs.clear()

func placeholder() -> Texture2D:
	if _placeholder == null:
		var img := Image.create(60, 88, false, Image.FORMAT_RGBA8)
		_placeholder = ImageTexture.create_from_image(img)
	return _placeholder

## Worker thread: decode, RGBA (the GPU's format: no conversion left for the upload) and mip levels.
static func _decode(job: Dictionary) -> void:
	var img := Image.load_from_file(job.file)
	if img and not img.is_empty():
		img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		job.img = img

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

## Least recently used first, never one drawn this frame or the last (a page of more cards than the budget holds
## stays whole while it is on screen).
func _evict() -> void:
	var now := Engine.get_process_frames()
	for old in _cards.keys():
		if _total <= BUDGET:
			break
		if int(_seen.get(old, 0)) >= now - 1:
			continue
		var gone: Texture2D = _cards[old]
		_cards.erase(old)
		_uncount(old)
		_queue.erase(old)
		_seen.erase(old)
		_dropped[old] = weakref(gone)
	if _dropped.size() > 1024:
		for k in _dropped.keys():
			if _dropped[k].get_ref() == null:
				_dropped.erase(k)
