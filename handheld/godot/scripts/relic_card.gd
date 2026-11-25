class_name RelicCard
## One relic as relic-inspect.js relicCard() shows it, drawn into a box on any canvas item: the art (with ×N for
## copies), the name, a status line, a price, the text (a shadow relic's benefit and drawback in two boxes), the Fusion
## Material of a fused relic (its pieces, or ??? until the fusion was found) and the fusion hints of a piece ("Fusion
## Material for" a fused relic, ??? while undiscovered, with how many of its pieces the run owns). Text shrinks to fit.

## opts: {count, status, price, art (px), owned (Array or null: the run's relics for the hints)}
static func draw(ci: CanvasItem, box: Rect2, key: String, opts: Dictionary = {}) -> void:
	var f := UIKit.font("text")
	var d := UIKit.font("display")
	var art_px: float = opts.get("art", minf(box.size.x * 0.5, box.size.y * 0.32))
	var y := box.position.y
	var tex := Backend.texture(DuelLook.relic_art(key))
	var art := Rect2(box.get_center().x - art_px / 2.0, y, art_px, art_px)
	var sb := UIKit.panel(Color("102632"), 12, Color("8fb3c4", 0.6) if ShopRules.relic_kind(key) != "cursed" else Color("c06bd8", 0.7))
	ci.draw_style_box(sb, art)
	if tex:
		PixelArt.region(ci, tex, art.grow(-4), UIKit.cover(tex, art.size))
	var count := int(opts.get("count", 1))
	if count > 1:
		var t := "×%d" % count
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 12.0
		ci.draw_rect(Rect2(art.end.x - w, art.position.y - 6, w, 30), Color("102632eb"))
		ci.draw_string(f, Vector2(art.end.x - w + 6, art.position.y + 18), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.COIN)
	y = art.end.y + 8.0
	var name := DuelLook.relic_name(key)
	UIKit.draw_outlined(ci, d, name, box.get_center().x, y + 38, box.size.x - 16, 40, UIKit.TEXT, 22)
	y += 48.0
	var status := str(opts.get("status", ""))
	if status != "":
		UIKit.draw_block(ci, d, Rect2(box.position.x, y, box.size.x, 30), status, 26, Color("ff9a9a"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		y += 32.0
	var price := str(opts.get("price", ""))
	if price != "":
		UIKit.draw_block(ci, d, Rect2(box.position.x, y, box.size.x, 30), price, 28, UIKit.COIN, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		y += 32.0
	var extras := _extras(key, opts.get("owned"))
	# Each line under the text is as tall as its wrapped lines need (pixel text keeps its 22 px, 24 px apart).
	var extra_h := 0.0
	var extra_lines: Array = []
	for e in extras:
		var tw := box.size.x - 16.0 - (44.0 if str(e.get("art", "")) != "" else 0.0)
		var lines := UIKit.wrap_lines(f, str(e.text), tw, UIKit.T_S)
		extra_lines.append(lines)
		extra_h += 22.0 + 24.0 * lines.size() + 8.0
	var text_box := Rect2(box.position.x, y + 4, box.size.x, box.end.y - y - 4 - extra_h)
	var text := DuelLook.relic_text(key)
	if ShopRules.relic_kind(key) == "cursed":
		var parts := cursed_parts(key, text)
		var half := (text_box.size.y - 8.0) / 2.0
		var good := Rect2(text_box.position, Vector2(text_box.size.x, half))
		var bad := Rect2(text_box.position + Vector2(0, half + 8.0), Vector2(text_box.size.x, half))
		ci.draw_style_box(UIKit.panel(Color("12352a"), 8, Color("5fd39a", 0.6)), good)
		ci.draw_style_box(UIKit.panel(Color("3a1420"), 8, Color("ff7a8a", 0.6)), bad)
		UIKit.draw_block(ci, f, good.grow(-10), parts[0], 26, Color("d9ffe9"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		UIKit.draw_block(ci, f, bad.grow(-10), parts[1], 26, Color("ffdde2"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	else:
		UIKit.draw_block(ci, f, text_box, text, 28, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true, 18)
	var ey := box.end.y - extra_h
	for n in extras.size():
		var e: Dictionary = extras[n]
		var lines: PackedStringArray = extra_lines[n]
		var r := Rect2(box.position.x, ey + 4, box.size.x, 22.0 + 24.0 * lines.size())
		ci.draw_style_box(UIKit.panel(Color("0b1c26"), 8, Color(1, 1, 1, 0.1)), r)
		var icon: Texture2D = Backend.texture(str(e.art)) if str(e.get("art", "")) != "" else null
		var x := r.position.x + 8
		if icon:
			PixelArt.region(ci, icon, Rect2(x, r.position.y + 5, 36, 36), UIKit.cover(icon, Vector2(36, 36)), Color(0.15, 0.15, 0.2) if e.get("hidden", false) else Color.WHITE)
			x += 44.0
		for i in lines.size():
			ci.draw_string(f, Vector2(x, r.position.y + 28.0 + 24.0 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.MUTED if e.get("hidden", false) else UIKit.TEXT)
		ey += r.size.y + 8.0

## experience-ui.js cursedParts: the relic's two parts, else its text split at ", but " or between sentences.
static func cursed_parts(key: String, text: String) -> Array:
	var info = Game.content.get("artifactInfo", {}).get(key)
	if info is Dictionary and info.get("parts") is Array and (info.parts as Array).size() == 2:
		return [str(info.parts[0]), str(info.parts[1])]
	var at := text.find(", but ")
	if at >= 0:
		return [text.substr(0, at) + ".", text.substr(at + 6)]
	var m := RegEx.create_from_string("\\.\\s+(?=[A-Z])").search(text)
	if m:
		return [text.substr(0, m.get_start() + 1), text.substr(m.get_end())]
	return [text, "This effect also changes your own side of the duel."]

## The lines under the text: a fused relic's Fusion Material (mobile.js fusionMaterialMarkup) and the fusion hints of a
## piece (relic-inspect.js fusionHint). [{art, text, hidden}]
static func _extras(key: String, owned) -> Array:
	var out: Array = []
	var mats: Dictionary = Game.content.get("fusionMaterials", {})
	var found: Array = Game.profile().get("fused_relics", []) if Game.profile().get("fused_relics") is Array else []
	if mats.get(key) is Dictionary:
		if not key in found:
			out.append({"art": "", "text": "Fusion Material: ???", "hidden": true})
		else:
			var f: Dictionary = mats[key]
			var need: Array = f.get("required", []) if f.get("required") is Array else []
			var rest: Array = (f.get("pieces", []) as Array).filter(func(p): return not p in need)
			var names: Array = need.map(func(p): return DuelLook.relic_name(str(p)))
			var any := int(f.get("needed", rest.size() + need.size())) - need.size()
			var tail := ", ".join(rest.map(func(p): return DuelLook.relic_name(str(p))))
			var text := "Fusion Material: " + ", ".join(names) + (" + " if not names.is_empty() and tail != "" else "") + (("Any %d of: " % any) if any < rest.size() else "") + tail
			out.append({"art": "", "text": text, "hidden": false})
	for fid in mats:
		var m = mats[fid]
		if not m is Dictionary or not key in m.get("pieces", []):
			continue
		var known: bool = fid in found
		var need_n := int(m.get("needed", (m.pieces as Array).size()))
		var line := "Fusion Material for " + (DuelLook.relic_name(str(fid)) if known else "???")
		if owned is Array:
			if fid in owned:
				line += " · Fused this run"
			else:
				var have := mini(need_n, (m.pieces as Array).filter(func(p): return p in owned).size())
				# Non-breaking spaces: "You own N of M" wraps as one unit (no orphan number on its own line).
				line += " · You\u00a0own\u00a0%d\u00a0of\u00a0%d" % [have, need_n]
		out.append({"art": DuelLook.relic_art(str(fid)), "text": line, "hidden": not known})
	return out.slice(0, 3)
