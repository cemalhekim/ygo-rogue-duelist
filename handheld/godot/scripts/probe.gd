extends Node
## Scripted test runs (development). YGO_PROBE holds steps separated by ";":
##   wait:1.5   up/down/left/right   a b x y lb rb lt rt start select   shot:/abs/path.png   quit
## Each input step waits 0.25 s afterwards so animations can play; tap:<input> sends it without the wait, so a
## following shot catches a transition mid-way (tap:start;wait:0.06;shot:...).
##   until:<ClassName>   waits (up to 20 s) until the active screen is of that class, e.g. until:RunPlaceholder
##   fail:<action>       makes the next campaign command with that action fail (failure feedback tests)
##   cmd:<action>=<value>  sends a campaign command and waits for it, e.g. cmd:cheat=alteregos (unlocks for a probe;
##                       the saves are the probe's own YGO_SAVES directory)
## Every step is printed ("probe: <step> (<screen class>)"). A shot waits for the next drawn frame; when the window does
## not draw (covered by a full-screen app on macOS) it draws the frame itself.

var _no_draw := false

func _ready() -> void:
	var script := OS.get_environment("YGO_PROBE")
	if script == "":
		return
	# Probe runs are silent (user, 2026-11-24), even without --audio-driver Dummy.
	AudioServer.set_bus_mute(0, true)
	await get_tree().create_timer(0.5).timeout
	for raw in script.split(";"):
		var step := raw.strip_edges()
		if step == "":
			continue
		print("probe: ", step, " (", Pad.screen.get_script().get_global_name() if Pad.screen and Pad.screen.get_script() else "", ")")
		if step.begins_with("wait:"):
			await get_tree().create_timer(float(step.substr(5))).timeout
		elif step.begins_with("shot:"):
			# macOS skips drawing while the window is covered (another app full screen); the shot then draws the frame itself.
			# Once the window turned out not to draw, later shots draw at once, so a mid-animation shot stays mid-way.
			var drawn := [false]
			if not _no_draw:
				RenderingServer.frame_post_draw.connect(func(): drawn[0] = true, CONNECT_ONE_SHOT)
				var until := Time.get_ticks_msec() + 500
				while not drawn[0] and Time.get_ticks_msec() < until:
					await get_tree().process_frame
			if not drawn[0]:
				_no_draw = true
				RenderingServer.force_draw(false)
			get_viewport().get_texture().get_image().save_png(step.substr(5))
			print("probe: shot ", step.substr(5))
		elif step.begins_with("until:"):
			var deadline := Time.get_ticks_msec() + 20000
			while Time.get_ticks_msec() < deadline and not (Pad.screen and Pad.screen.get_script() and Pad.screen.get_script().get_global_name() == step.substr(6)):
				await get_tree().process_frame
		elif step.begins_with("cmd:"):
			var parts := step.substr(4).split("=", true, 1)
			await Game.command(parts[0], parts[1] if parts.size() > 1 else null)
		elif step.begins_with("fail:"):
			Game.fail_next = step.substr(5)
		elif step.begins_with("tap:"):
			Pad.inject(step.substr(4))
		elif step == "quit":
			# The audio server lets go of a stream only on a later mix; quitting while one plays leaks it.
			Sfx.release()
			await get_tree().create_timer(0.1).timeout
			get_tree().quit()
			return
		else:
			Pad.inject(step)
			await get_tree().create_timer(0.25).timeout
