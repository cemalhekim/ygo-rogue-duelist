class_name DuelPrompts
## The one place that decides which window answers an engine prompt you hold that is not your Main or Battle Phase
## command (those are answered on the board: the action menu and the phase bar). For now every prompt type gets the
## generic DuelPromptDialog; the dedicated prompt screens (target pick on the field, attack aim, chain reactions,
## zone pick, …) plug in here by type. The window emits `answer(response)`; {"auto": true} asks for the engine's own
## legal default (a prompt the generic window cannot list, e.g. counters).

static func ui_for(m: Dictionary, info: Dictionary) -> Modal:
	return DuelPromptDialog.new(m, info)
