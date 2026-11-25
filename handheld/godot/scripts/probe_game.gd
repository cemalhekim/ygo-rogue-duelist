extends "res://scripts/game.gd"
## The Game autoload in a scripted probe run (probe.gd swaps it in before any screen exists): "fail:<action>" makes the
## next campaign command with that action fail without reaching the backend, after a short delay so the busy state is
## visible, so a probe can show the failure feedback. Never part of a normal run.

var fail_next := ""
## "failafter:<action>": the next command with that action reaches the backend (and is processed), then reports a
## failure, as a campaign that raised after writing part of its result would.
var fail_after := ""

func command(action: String, value: Variant = null, refusable: bool = false) -> Variant:
	if action == fail_next:
		fail_next = ""
		last_ok = false
		last_error = ""
		await get_tree().create_timer(0.6).timeout
		return null
	if action == fail_after:
		fail_after = ""
		await super(action, value, refusable)
		last_ok = false
		last_error = "probe: %s failed after it was processed" % action
		return null
	return await super(action, value, refusable)
