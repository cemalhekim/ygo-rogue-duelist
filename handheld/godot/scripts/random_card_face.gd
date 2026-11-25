class_name RandomCardFace
extends Node
## Randomized (Random Pack) card pictures, put together at runtime from existing scans exactly as the web's
## randomized-card-art.js does: a "donor" card of the same frame (Spells/Traps: of the same sub-type) gives the frame,
## the name bar is painted over, the art card's illustration fills the art box, another card of the rolled Attribute
## lends its orb, the donor's star is repeated for the Level, and the name, type line, text and ATK/DEF are written on
## (RandomCardPaint). Every screen gets it through Game.card_image(): the picture is served by Backend.texture() under
## its own path ("random-cards/<id>.png"), so all screens switch at once.
##
## A composed picture is saved to a disk cache (FaceDisk: under the saves root, named by the composer version and the
## card's data) and served like a scan by the card cache (CardCache: one texture per path, in its memory budget,
## reloaded from the disk cache when it comes back; a transparent placeholder until it is there). A randomized card
## never shows another card's scan as its picture: one that cannot be made after RETRIES attempts (no frame donor,
## no card data, a read-back failure) shows the card back with its name, with one warning. A composed picture whose
## disk save fails is still shown from memory (it is the right picture) and made again only if it is needed after
## being dropped. Game queues the run's pool and shop stock ahead of display (web drawInBackground / drawShopStock), and a
## screen's own request jumps that queue; the pack theatre holds a card's flip until it is_ready(). The scan work
## (decoding the 600x875 scans, blits and fills, ~7 ms a card) runs on a worker thread, one card at a time; the text
## is drawn into a SubViewport and read back after that frame. Pictures stay for the run (Game.sync_random clears them
## when the run changes); the scans read for composing are let go once the queue is empty.

## Composed at the high-resolution scans' size (handheld/assets/cards-hd, 600x875), so a composed face is as sharp
## as the scans beside it; a donor without an HD scan (a custom card) is scaled up to it.
const W := 600
const H := 875
# Positions are fractions of the card (web randomized-card-art.js).
const ART := [0.1148, 0.1822, 0.8803, 0.707]
const NAME := [0.062, 0.043, 0.828, 0.1068]
const ORB := [0.8915, 0.0745, 0.0445]
const STAR := [0.8615, 0.144, 0.0328, 0.0235]
const STAR_STEP := 0.0656
const STAR_ROW := [0.07, 0.118, 0.93, 0.168]
const TEXT := [0.072, 0.752, 0.928, 0.905]
const TEXT_ST := [0.072, 0.752, 0.928, 0.94]
const STATS := [0.42, 0.911, 0.924, 0.942]
## Frame and orb donor scans kept while a batch is composed (many cards share them); art donors are never kept.
const DONOR_CACHE := 24
## Attempts at a card whose picture failed before it keeps its fallback.
const RETRIES := 3

## id -> {sig: String, done: bool, failed: bool}: done once the picture of that data is in the disk cache; failed once
## RETRIES attempts at it failed (its fallback shows)
var _faces := {}
var _queue: Array[int] = []
var _images := {}
var _real: Array = []
var _generation := 0
var _in_flight := 0
var _failures := {}
var _orb_mask: Image
## The card whose scan work runs on the worker thread: {id, f, card, generation, base, scan} (the worker's until
## _job_task is done). While it runs, only that thread touches _images and _orb_mask.
var _job := {}
var _job_task := -1
## Finished pictures being saved to the disk cache on workers: [{task, id, f, generation, save: FaceDisk.job()}].
var _saves: Array = []

static func path_of(id: int) -> String:
	return "random-cards/%d.png" % id

## The texture path of a randomized card's picture. The first request (or one after the card's data changed, or after a
## failed attempt) queues its composing: at the front for a card on screen, at the back for one queued ahead (`ahead`).
func face_path(id: int, card: Dictionary, ahead: bool = false) -> String:
	var sig := _signature(card)
	var f = _faces.get(id)
	if f == null:
		f = {"sig": "", "done": false, "failed": false}
		_faces[id] = f
	if f.sig != sig:
		f.sig = sig
		f.failed = false
		_failures.erase(id)
		f.done = FaceDisk.valid(FaceDisk.file(id, sig))
		_queue.erase(id)
		if f.done:
			pass
		elif ahead:
			_queue.append(id)
		else:
			_queue.push_front(id)
	elif not ahead and not f.done and not f.failed and _queue.has(id) and _queue[0] != id:
		_queue.erase(id)
		_queue.push_front(id)
	return path_of(id)

## The disk cache file of the card's current picture, "" while it is not made.
func disk_file(id: int) -> String:
	var f = _faces.get(id)
	return FaceDisk.file(id, f.sig) if f != null and f.done and f.sig != "" else ""

## The saved picture `file` of card `id` could not be read: it is deleted and the card made again (an attempt).
func disk_failed(id: int, file: String) -> void:
	FaceDisk.remove(file)
	var f = _faces.get(id)
	if f != null and f.done and FaceDisk.file(id, f.sig) == file:
		push_warning("Randomized card %d: its saved picture %s could not be read; made again" % [id, file.get_file()])
		f.done = false
		_failed(id, f, "its saved picture could not be read")

## A card whose attempts all failed: {files: its fallback scans, why}; {} otherwise.
func failure(id: int) -> Dictionary:
	var f = _faces.get(id)
	if f == null or not f.failed:
		return {}
	return {"why": "randomized card %d could not be made (%d attempts)" % [id, int(_failures.get(id, 0))]}

## The card cache needs the picture of `id` and it is neither saved nor being made (it was shown from memory after a
## failed save, then dropped): it is made again, first in the queue.
func ensure(id: int) -> void:
	var f = _faces.get(id)
	if f == null or f.done or f.failed or (not _job.is_empty() and _job.id == id):
		return
	for s in _saves:
		if s.id == id:
			return
	if not _queue.has(id) or _queue[0] != id:
		_queue.erase(id)
		_queue.push_front(id)

## Keeps only the disk cache files of the run's randomized cards (called when they are known; earlier sessions' and
## other runs' files go, and the folder stays bounded).
func prune(cards: Array) -> void:
	var keep := {}
	for c in cards:
		if c is Dictionary and c.get("randomized") is Dictionary:
			keep[FaceDisk.file(int(c.id), _signature(c)).get_file()] = true
	FaceDisk.prune(keep)

## Forgets every picture (a different run: its cards reuse the same ids, web clearRandomCards).
func clear() -> void:
	_wait_job()
	_wait_saves()
	Backend.cards.forget_faces()
	FaceDisk.prune({})
	_faces.clear()
	_queue.clear()
	_images.clear()
	_failures.clear()
	_generation += 1

func _signature(card: Dictionary) -> String:
	var r: Dictionary = card.get("randomized", {})
	return "%s|%s|%s|%s|%s|%s|%s|%s" % [card.get("name"), card.get("desc"), card.get("atk"), card.get("defense"),
		card.get("level"), card.get("attribute"), r.get("art_from"), r.get("type_line")]

## Probe fault hooks: nothing is composed (the card cache's timeout shows the fallback); no card finds a frame donor.
var hold := false
var fault_nodonor := false

func _process(_delta: float) -> void:
	if hold:
		return
	for job in _saves.duplicate():
		if WorkerThreadPool.is_task_completed(job.task):
			WorkerThreadPool.wait_for_task_completion(job.task)
			_saves.erase(job)
			_saved(job)
	if not _job.is_empty():
		if not WorkerThreadPool.is_task_completed(_job_task):
			return
		_finish(_wait_job())
	if _queue.is_empty():
		if _in_flight == 0 and not _images.is_empty():
			_images.clear()
		return
	_start(_queue.pop_front())

## The job on the worker thread, finished (waits for it); {} when none.
func _wait_job() -> Dictionary:
	var job := _job
	_job = {}
	if not job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_job_task)
	return job

func _wait_saves() -> void:
	for job in _saves:
		WorkerThreadPool.wait_for_task_completion(job.task)
	_saves.clear()

func _exit_tree() -> void:
	_wait_job()
	_wait_saves()

## A finished picture (composed, or the fallback scan) goes to the disk cache on a worker (FaceDisk.save).
func _store(id: int, f: Dictionary, img: Image) -> void:
	var save := FaceDisk.job(img, FaceDisk.file(id, f.sig))
	var task := WorkerThreadPool.add_task(FaceDisk.save.bind(save), false, "randomized card face save")
	_saves.append({"task": task, "id": id, "f": f, "sig": f.sig, "generation": _generation, "save": save})

## Main thread: the picture is in the disk cache (shown at once where it is on screen), or its save failed (another
## attempt).
func _saved(job: Dictionary) -> void:
	var f: Dictionary = job.f
	if job.generation != _generation or _faces.get(job.id) != f or f.sig != job.sig:
		return
	if not job.save.ok:
		# The composed picture is right: shown from memory; the disk write is skipped (made again if it is needed
		# after the cache drops it).
		if not f.get("unsaved_warned", false):
			push_warning("Randomized card %d: its picture could not be saved to the disk cache; shown from memory" % job.id)
			f.unsaved_warned = true
		Backend.cards.face_ready(path_of(job.id), job.save.img)
		return
	f.done = true
	Backend.cards.face_ready(path_of(job.id), job.save.img)

## A failed attempt: made again at once while attempts are left; after RETRIES the card shows the card back with its
## name, with one warning.
func _failed(id: int, f: Dictionary, why: String) -> void:
	_failures[id] = int(_failures.get(id, 0)) + 1
	if _failures[id] < RETRIES:
		_queue.erase(id)
		_queue.push_front(id)
		return
	f.failed = true
	Backend.cards.face_failed(path_of(id), [], "randomized card %d: %s (%d attempts)" % [id, why, _failures[id]])

## Starts a card: its scan work goes to the worker thread (Images only; the card data and the donor pool are read
## here first).
func _start(id: int) -> void:
	var f = _faces.get(id)
	if f == null:
		return
	var card := Game.card(id)
	if card.is_empty():
		_failed(id, f, "no card data to draw")
		return
	if _real.is_empty():
		_real = Game.content.get("cards", []).filter(func(c): return float(c.id) < 100000000)
	Game.scan_path(0)
	var job := {"id": id, "f": f, "card": card, "generation": _generation, "base": null, "nodonor": fault_nodonor}
	_job_task = WorkerThreadPool.add_task(_work.bind(job), false, "randomized card face")
	_job = job

## Worker thread: the scan-built part (null without a frame donor).
func _work(job: Dictionary) -> void:
	job.base = null if job.nodonor else _base(job.card)

## Main thread, the scan work done: the text is drawn over it in a SubViewport.
func _finish(job: Dictionary) -> void:
	var id: int = job.id
	var f: Dictionary = job.f
	# The run changed or the card was redone while this was being made: the picture belongs to a card that is gone.
	if job.generation != _generation or _faces.get(id) != f:
		return
	var card: Dictionary = job.card
	var base: Image = job.base
	if base == null:
		# No frame donor: a failed attempt (never another card's scan as this card's picture).
		_failed(id, f, "no frame donor")
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var paint := RandomCardPaint.new()
	paint.card = card
	paint.base = ImageTexture.create_from_image(base)
	paint.size = Vector2(W, H)
	vp.add_child(paint)
	add_child(vp)
	_in_flight += 1
	_read_back(vp, id, f, _generation)

func _read_back(vp: SubViewport, id: int, f: Dictionary, generation: int) -> void:
	await RenderingServer.frame_post_draw
	_in_flight -= 1
	var img := vp.get_texture().get_image()
	vp.queue_free()
	# The run changed or the card was redone while this was drawing: the picture belongs to a card that is gone.
	if generation != _generation or _faces.get(id) != f:
		return
	if img == null or img.is_empty():
		_failed(id, f, "the picture could not be read back")
		return
	_store(id, f, img)

## The scan-built part: frame, painted-over name bar, orb, stars, art, cleared text box and stat line (worker thread).
func _base(card: Dictionary) -> Image:
	var d := donors_for(card, _real)
	if d.is_empty():
		return null
	var frame := _image(d.frame, true)
	var art := _image(d.art, false)
	if frame == null or art == null:
		return null
	var img := frame.duplicate() as Image
	var mon := int(card.data.type) & 1 != 0
	_fill(img, NAME)
	if mon:
		var orb := _image(d.orb, true) if d.orb > 0 else null
		if orb:
			var r := roundi(ORB[2] * W)
			var at := Vector2i(roundi(ORB[0] * W) - r, roundi(ORB[1] * H) - r)
			img.blit_rect_mask(orb, _mask(), Rect2i(at, Vector2i(r * 2, r * 2)), at)
		if not d.keep_stars:
			var star_at := Vector2i(roundi((STAR[0] - STAR[2]) * W), roundi((STAR[1] - STAR[3]) * H))
			var star := img.get_region(Rect2i(star_at, Vector2i(ceili(STAR[2] * 2 * W), ceili(STAR[3] * 2 * H))))
			_fill(img, STAR_ROW)
			for i in int(card.get("level", 0)):
				img.blit_rect(star, Rect2i(Vector2i.ZERO, star.get_size()), star_at - Vector2i(roundi(i * STAR_STEP * W), 0))
	# Art from the art card, cut a little inside its box so none of that card's border comes along.
	var inset := 0.006
	var inset_bottom := 0.014
	var aw := art.get_width()
	var ah := art.get_height()
	var src := Rect2i(roundi((ART[0] + inset) * aw), roundi((ART[1] + inset) * ah),
		roundi((ART[2] - ART[0] - 2 * inset) * aw), roundi((ART[3] - ART[1] - inset - inset_bottom) * ah))
	var dst := Rect2i(roundi(ART[0] * W), roundi(ART[1] * H), roundi((ART[2] - ART[0]) * W), roundi((ART[3] - ART[1]) * H))
	var cut := art.get_region(src)
	cut.resize(dst.size.x, dst.size.y, Image.INTERPOLATE_BILINEAR)
	img.blit_rect(cut, Rect2i(Vector2i.ZERO, dst.size), dst.position)
	_fill(img, TEXT if mon else TEXT_ST)
	if mon:
		_fill(img, STATS)
	return img

## web donorsFor: which real card lends each part. Stable choices (first match in the content's order) so a card
## always looks the same.
static func donors_for(card: Dictionary, pool: Array) -> Dictionary:
	var r: Dictionary = card.get("randomized", {})
	var t := int(card.data.type)
	var frame: Dictionary = {}
	if t & 1:
		var rf := str(r.get("frame", ""))
		var want := rf if rf in ["normal", "fusion", "ritual"] else "effect"
		var level := int(card.get("level", 0))
		var attribute := str(card.get("attribute", ""))
		var ok := func(c: Dictionary) -> bool:
			var ct := int(c.data.type)
			return ct & 1 != 0 and _frame_of(ct) == want and ct & (0x4000 | 0x200 | 0x400000) == 0
		frame = _first(pool, func(c): return ok.call(c) and int(c.level) == level and str(c.attribute) == attribute)
		if frame.is_empty():
			frame = _first(pool, func(c): return ok.call(c) and int(c.level) == level)
		if frame.is_empty():
			frame = _first(pool, func(c): return ok.call(c) and int(c.level) >= 1)
	else:
		var kind := "Spell Card" if t & 2 else "Trap Card"
		frame = _first(pool, func(c): return str(c.type) == kind and str(c.race) == str(r.get("sub", "")))
	if frame.is_empty():
		return {}
	var orb := 0
	if t & 1 and str(frame.attribute) != str(card.get("attribute", "")):
		var o := _first(pool, func(c): return int(c.data.type) & 1 != 0 and str(c.attribute) == str(card.get("attribute", "")))
		orb = int(o.id) if not o.is_empty() else 0
	return {"frame": int(frame.id), "art": int(r.get("art_from", 0)), "orb": orb,
		"keep_stars": t & 1 != 0 and int(frame.level) == int(card.get("level", 0))}

static func _frame_of(t: int) -> String:
	return "fusion" if t & 0x40 else "ritual" if t & 0x80 else "effect" if t & 0x20 else "normal"

static func _first(pool: Array, test: Callable) -> Dictionary:
	for c in pool:
		if test.call(c):
			return c
	return {}

## A card scan at the composing size. `keep`: a frame or orb donor, kept (bounded) while the queue is worked through.
func _image(id: int, keep: bool) -> Image:
	if id <= 0:
		return null
	if _images.has(id):
		return _images[id]
	var file := Backend.asset(Game.scan_path(id))
	var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
	if img:
		img.convert(Image.FORMAT_RGB8)
		if img.get_size() != Vector2i(W, H):
			img.resize(W, H, Image.INTERPOLATE_CUBIC)
	if keep:
		if _images.size() >= DONOR_CACHE:
			_images.erase(_images.keys()[0])
		_images[id] = img
	return img

## Paints a box with its own median colour (web fill), over the donor's printed name, stars, text or stats.
static func _fill(img: Image, box: Array) -> void:
	var rect := Rect2i(roundi(box[0] * W), roundi(box[1] * H), roundi((box[2] - box[0]) * W), roundi((box[3] - box[1]) * H))
	# The median of a quarter-size copy (as every 4th pixel of the 288-wide scans did): the same colour, far less work.
	var small := img.get_region(rect)
	small.resize(maxi(1, rect.size.x / 4), maxi(1, rect.size.y / 4), Image.INTERPOLATE_NEAREST)
	var data := small.get_data()
	var ch := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for i in range(0, data.size() - 2, 6):
		for k in 3:
			ch[k].append(data[i + k])
	for k in 3:
		ch[k].sort()
	var mid: int = ch[0].size() >> 1
	img.fill_rect(rect, Color8(ch[0][mid], ch[1][mid], ch[2][mid]))

## The orb's circle (blit_rect_mask needs a mask of the source's size).
func _mask() -> Image:
	if _orb_mask == null:
		_orb_mask = Image.create(W, H, false, Image.FORMAT_RGBA8)
		var c := Vector2(ORB[0] * W, ORB[1] * H)
		var r := ORB[2] * W
		for y in range(floori(c.y - r) - 1, ceili(c.y + r) + 2):
			for x in range(floori(c.x - r) - 1, ceili(c.x + r) + 2):
				if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
					_orb_mask.set_pixel(x, y, Color.WHITE)
	return _orb_mask

