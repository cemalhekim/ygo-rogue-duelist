extends Node
## Game data shared by every screen: the static content (android/web/content.json, the same file the web client
## reads) and the campaign state, refreshed by every campaign command exactly as the web client's command() does.

signal changed

var content: Dictionary = {}
var state: Dictionary = {}
var _card_by_name := {}
var _card_by_id := {}

func load_content() -> void:
	if not content.is_empty():
		return
	var text := FileAccess.get_file_as_string(Backend.asset("content.json"))
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		content = parsed
		for c in content.get("cards", []):
			_card_by_name[c.name] = c
			_card_by_id[int(c.id)] = c

## Runs a campaign command. A full reply replaces the state; a partial reply ({partial:true, result, ...patch}) patches it.
func command(action: String, value: Variant = null) -> Variant:
	var reply = await Backend.campaign(action, value)
	if not (reply is Dictionary):
		return null
	if reply.get("partial", false):
		for k in reply:
			if k not in ["partial", "persist", "result"]:
				state[k] = reply[k]
	else:
		state = reply
	changed.emit()
	return reply.get("result")

func card_named(name: String) -> Dictionary:
	return _card_by_name.get(name, {})

func card(id: int) -> Dictionary:
	return _card_by_id.get(id, {})

func character(index: int) -> Dictionary:
	var list: Array = content.get("characters", [])
	return list[index] if index >= 0 and index < list.size() else {}

func profile() -> Dictionary:
	return state.get("profile", {})

func unlocked(index: int) -> bool:
	for v in profile().get("unlocked", []):
		if int(v) == index:
			return true
	return false

func character_level(index: int) -> int:
	var levels = profile().get("character_levels", {})
	if levels is Dictionary:
		return int(levels.get(str(index), levels.get(index, -1)))
	if levels is Array and index < levels.size() and levels[index] != null:
		return int(levels[index])
	return -1

## The condition that unlocks a locked duelist (achievement row "character:<index>").
func unlock_text(index: int) -> String:
	for row in state.get("achievements", []):
		if row.get("id", "") == "character:%d" % index:
			return str(row.get("description", ""))
	return ""
