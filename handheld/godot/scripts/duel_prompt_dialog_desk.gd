class_name DuelPromptDialogDesk
## DuelPromptDialog's desk mode (keyboard and mouse plan): its tiles and buttons ("d:<i>", the page's focusable items)
## as pointer targets (hover focuses, a click is A, a right click on a known card inspects it) and the number keys on
## its choice buttons (web choiceButtons: the window's [data-response] buttons).

static func targets(d: DuelPromptDialog) -> Array:
	var out: Array = []
	var items := d._items()
	for i in items.size():
		var it: Dictionary = items[i]
		var known: bool = it.has("tile") and int(d.tiles[int(it.tile)].get("code", 0)) > 0 and d.tiles[int(it.tile)].get("known", true) != false
		out.append({"id": "d:%d" % i, "rect": d.to_stage(it.rect), "inspect": known})
	return out

static func focus(d: DuelPromptDialog, id: Variant) -> void:
	var i := DuelPromptUI._id_index(id)
	if i < 0 or i >= d._items().size() or i == d.sel or not d.live():
		return
	d.sel = i
	Sfx.play("tick")
	d._update_legend()

## Right click / the inspect key on a known card tile: its card window.
static func inspect(d: DuelPromptDialog, id: Variant) -> bool:
	var i := DuelPromptUI._id_index(id)
	var items := d._items()
	if i < 0 or i >= items.size() or not items[i].has("tile"):
		return false
	var code := int(d.tiles[int(items[i].tile)].get("code", 0))
	if code <= 0:
		return false
	Sfx.play("open")
	d.screen.push(CardDialog.new(code))
	return true

static func choose_nth(d: DuelPromptDialog, n: int) -> bool:
	if d.mode == "pick":
		return false
	var items := d._items()
	var buttons := items.filter(func(it): return it.has("button"))
	if n < 1 or n > buttons.size():
		return false
	d.sel = items.find(buttons[n - 1])
	d._press()
	return true
