extends Node
## Scripted test runs (development). YGO_PROBE holds steps separated by ";":
##   wait:1.5   up/down/left/right   a b x y lb rb lt rt start select   shot:/abs/path.png   quit
## Each input step waits 0.25 s afterwards so animations can play; tap:<input> sends it without the wait, so a
## following shot catches a transition mid-way (tap:start;wait:0.06;shot:...).

func _ready() -> void:
	var script := OS.get_environment("YGO_PROBE")
	if script == "":
		return
	await get_tree().create_timer(0.5).timeout
	for raw in script.split(";"):
		var step := raw.strip_edges()
		if step == "":
			continue
		if step.begins_with("wait:"):
			await get_tree().create_timer(float(step.substr(5))).timeout
		elif step.begins_with("shot:"):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(step.substr(5))
			print("probe: shot ", step.substr(5))
		elif step.begins_with("tap:"):
			Pad.inject(step.substr(4))
		elif step == "quit":
			get_tree().quit()
			return
		else:
			Pad.inject(step)
			await get_tree().create_timer(0.25).timeout
