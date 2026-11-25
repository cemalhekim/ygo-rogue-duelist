class_name Curses
## Boss curses (web experience-ui.js): names from content.curses, the description (stronger wording from Challenge
## LVL 2), the icon and the stacks (repeated curses shown once with ×N).

const LEVEL2 := {
	"frailty": "Your monsters lose 400 ATK.", "enemy_power": "Enemy monsters gain 400 ATK.", "hunger": "Your monsters lose 600 DEF.",
	"tax": "Take 500 damage at the end of each of your turns.", "mercy": "Your outgoing battle damage is reduced to one third.",
	"drain": "Start this duel with 2000 fewer LP, minimum 1000.", "brittle": "Your monsters lose 200 ATK and 400 DEF.",
	"short_handed": "Start this duel with 3 fewer cards in your hand, minimum 1.",
	"exposed": "You take twice as much battle damage during this duel.",
	"fireproof_vest": "Your opponent takes no effect damage during this duel.",
	"spell_jammer": "Activating a Spell Card costs 600 LP.", "trap_jammer": "Activating a Trap Card costs 600 LP.",
	"monster_jammer": "Activating a monster effect costs 600 LP.",
	"shield_breaker": "You cannot Summon or Set monsters in Defense Position. Effects that would Summon a monster in Defense Position cannot be activated.",
	"relic_mirror": "Your opponent gets 4 random relics you have during this duel.",
	"hand_limiter": "Your hand size limit is reduced by 3 (min. 0).", "no_specials": "You cannot Special Summon monsters.",
	"miller": "Once per Duel, during your Standby Phase, send the top 50% of your Deck to the GY (rounded down).",
	"effect_reverser": "Effect damage you inflict to your opponent becomes healing, and healing you give your opponent becomes damage.",
	"no_recovery": "You cannot recover LP during this duel.",
	"rain_of_mercy": "At the start of your opponent's Standby Phase, they gain 800 LP.",
	"mirror_stats": "Swap the original ATK and DEF of only your monsters.",
}
const ICONS := {
	"frailty": "increase-decrease-atk-def", "hunger": "increase-decrease-atk-def", "enemy_power": "increase-decrease-atk-def",
	"brittle": "increase-decrease-atk-def", "mirror_stats": "increase-decrease-atk-def", "tax": "reduce-life-points",
	"drain": "reduce-life-points", "exposed": "reduce-life-points", "no_recovery": "recover-life-points",
	"fireproof_vest": "recover-life-points", "effect_reverser": "recover-life-points",
	"rain_of_mercy": "recover-life-points-swapped", "shield_breaker": "change-card-position", "relic_mirror": "get-control",
	"hand_limiter": "hand-destruction", "no_specials": "special-summon", "miller": "deck-destruction",
	"spell_jammer": "cancel-out-effect", "trap_jammer": "cancel-out-effect", "monster_jammer": "cancel-out-effect",
	"short_handed": "hand-destruction", "mercy": "restrict-attack", "relic_seal": "cancel-out-effect",
}

static func name(key: String) -> String:
	var row = Game.content.get("curses", {}).get(key)
	return str(row[0]) if row is Array and row.size() > 0 else key

static func description(key: String, level: int) -> String:
	var row = Game.content.get("curses", {}).get(key)
	var base := str(row[1]) if row is Array and row.size() > 1 else ""
	return LEVEL2.get(key, base) if level >= 2 else base

## web .curse-icon.curse-* / run-card.js CURSE_TINTS: curses that share an icon are colour-shifted apart
## ([invert, hue-rotate degrees, saturate]).
const TINTS := {
	"hand_limiter": [false, 200.0, 1.25], "fireproof_vest": [false, 150.0, 1.25], "effect_reverser": [true, 270.0, 1.25],
	"spell_jammer": [false, 120.0, 1.25], "trap_jammer": [false, 240.0, 1.25], "monster_jammer": [false, 40.0, 1.25],
	"hunger": [false, 72.0, 1.25], "enemy_power": [false, 144.0, 1.25], "brittle": [false, 216.0, 1.25],
	"mirror_stats": [false, 288.0, 1.25], "drain": [false, 120.0, 1.2], "exposed": [true, 35.0, 1.15],
}

## The curse's icon path. A tinted curse gets its own path, whose texture (the icon with the web's CSS filter applied
## pixel by pixel, once) is registered with Backend.texture, so every place that draws a curse icon shows the tint.
static func icon(key: String) -> String:
	var path := "assets/icons/yugipedia/genres-%s.png" % ICONS.get(key, "cancel-out-effect")
	if not TINTS.has(key):
		return path
	var tinted := path + "#" + key
	if not Backend.has_texture(tinted):
		var base := Backend.texture(path)
		var src: Texture2D = base.diffuse_texture if base is CanvasTexture else base
		Backend.register_texture(tinted, Backend.twin(_tint(src.get_image(), TINTS[key])) if base else null)
	return tinted

## CSS filter: invert(1) hue-rotate(deg) saturate(s), in that order, with the CSS filter-effects matrices.
static func _tint(img: Image, t: Array) -> Texture2D:
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# The base icon is mipmapped (Backend.texture): tint the full size only, then make its mip levels again.
	img.clear_mipmaps()
	var a := cos(deg_to_rad(t[1]))
	var b := sin(deg_to_rad(t[1]))
	var h := Basis(Vector3(0.213 + 0.787 * a - 0.213 * b, 0.213 - 0.213 * a + 0.143 * b, 0.213 - 0.213 * a - 0.787 * b),
		Vector3(0.715 - 0.715 * a - 0.715 * b, 0.715 + 0.285 * a + 0.140 * b, 0.715 - 0.715 * a + 0.715 * b),
		Vector3(0.072 - 0.072 * a + 0.928 * b, 0.072 - 0.072 * a - 0.283 * b, 0.072 + 0.928 * a + 0.072 * b))
	var s: float = t[2]
	var sat := Basis(Vector3(0.213 + 0.787 * s, 0.213 - 0.213 * s, 0.213 - 0.213 * s),
		Vector3(0.715 - 0.715 * s, 0.715 + 0.285 * s, 0.715 - 0.715 * s),
		Vector3(0.072 - 0.072 * s, 0.072 - 0.072 * s, 0.072 + 0.928 * s))
	var m := sat * h
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var v := Vector3(c.r, c.g, c.b)
			if t[0]:
				v = Vector3.ONE - v
			v = m * v
			img.set_pixel(x, y, Color(clampf(v.x, 0.0, 1.0), clampf(v.y, 0.0, 1.0), clampf(v.z, 0.0, 1.0), c.a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## [{key, count}] in first-seen order.
static func stacks(keys: Array) -> Array:
	var out: Array = []
	for k in keys:
		var found := false
		for s in out:
			if s.key == str(k):
				s.count += 1
				found = true
		if not found:
			out.append({"key": str(k), "count": 1})
	return out
