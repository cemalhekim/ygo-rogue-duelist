extends Node
## Scripted test runs (development). YGO_PROBE holds steps separated by ";":
##   wait:1.5   up/down/left/right   a b x y lb rb lt rt start select   shot:/abs/path.png   quit
## Each input step waits 0.25 s afterwards so animations can play; tap:<input> sends it without the wait, so a
## following shot catches a transition mid-way (tap:start;wait:0.06;shot:...).
##   until:<ClassName>   waits (up to 20 s) until the active screen is of that class, e.g. until:RunEnd; on a timeout
##                       the run fails: an ERROR in the log and exit code 1
##   shop:focus=<kind>[:<i>]  debug: puts the shop's focus on a part (tour, scorecard, relics, keeper, strip, item:<i>)
##   fail:<action>       makes the next campaign command with that action fail (failure feedback tests; probe_game.gd)
##   failafter:<action>  the next campaign command with that action is processed, then reported as failed
##   cmd:<action>=<value>  sends a campaign command and waits for it, e.g. cmd:cheat=alteregos (unlocks for a probe;
##                       the saves are the probe's own YGO_SAVES directory); a JSON value ({…}, […], a number) is sent
##                       parsed, whole numbers as integers
##   settings:<key>=<json>  changes a setting as the Settings window does and saves it (cmd "settings")
##   device:<key>=<json>    sets a device preference (handheld-device.json), e.g. device:ygo-deck-stacks="1"
##   pixel:<off|soft|strong>  the Pixel look setting (saved in the probe's device settings), applied at once
##   fault:read=<text> / fault:facesave / fault:facecorrupt / fault:facehold / fault:facego / fault:nodonor  debug fault hooks for card pictures
##   decodes             prints how many card picture decode jobs have started (also printed at quit)
##   duelfail:<m>[,<m>]  each listed duel method fails once (the duel loop's stall: duelfail:auto,choices)
##   hosthang           the game engine stops answering but stays alive (request watchdog tests; macOS/Linux)
##   hoststop           stops the game engine (host.mjs) at once, as a crash would (EngineStoppedNotice tests)
##   windowmode:apply   applies the saved full screen choice as at start (skipped at a probe's own start)
##   padmode:exported   input rules of an exported Windows build with a joypad connected (keyboard/mouse shows the
##                       Desktop mode banner)
##   banner:key / banner:joy / banner:touch  feeds a real key press / joypad release event through Pad (Desktop mode banner tests)
##   summary:<card id>   Task 8F evidence: puts that card first in the open pack summary's second pack and lays the
##                       page out again (a long card name on demand)
##   gallery:<kind>      Task 8F evidence: all Duel Links figures in one frame kind (tile hero slot map reel runend)
##   device              prints the OS, GPU, window, screen and refresh rate, vsync, audio driver and controllers
##   texmem              prints the texture memory in use and the card cache's size
##   fps:<seconds>       prints the frame time over that long with no frame cap and no vsync
##   framewatch:on / framewatch:off  prints the longest frame between the two (and how many took over 20 ms)
##   modal:<ClassName>   waits (up to 20 s) until the active screen's top dialog is of that class; fails like until:
##   hold:<button> / release:<button>   presses / lets go of a button without waiting (hold LT to peek)
##   duel:ready / duel:wait  waits until you hold a prompt the screen shows (the CPU's turns play by themselves)
##   duel:until=<cue>    waits until a cue starts and its card is a moment into its flight: flight, cpu-flight, draw,
##                       destroy-flight, lp, attack, turn, any cue kind (cue:<kind> for a kind that is also an
##                       effect name); a duel effect (probe_juice.gd: hit, heal, finisher, summon, stat, cutin, …)
##   duel:chain=<always|sometimes|never>  debug: the chain mode (web chain toggle) for this duel
##   duel:toss=manual|auto  your own coin toss / dice roll waits for a pad A (manual) or is started by the probe (auto)
##   duel:setting=<key>=<true|false>  debug: a gameplay setting for this run only (autoPlacement, autoPickSingle)
##   duel:seek=<action>  plays on until your Main Phase prompt offers that action ("Set", "Activate") on a card
##   duel:seekprompt=any|other  plays on until an answer window is open (other: of another kind than the last one)
##   duel:answer         answers the open answer window with the engine's choice, without waiting for it to resolve
##   duel:close          closes the action menu / phase bar / card views over the duel
##   duel:pick=<label>   moves the open action menu / Options / prompt window to that entry (then "a" chooses it)
##   duel:auto=<n>       answers your next n prompts with the engine's own choice (through the duel loop, recorded in
##                       the run like any answer)
##   duel:turn=<n>       the same until turn n and you hold the prompt
##   duel:play           the same until the duel ends and its result shows (a whole duel)
##   duel:playaim        a whole duel like duel:play, every attack declared with pad presses through the aim
##   duel:board          the same, your side turning a monster to defence and Setting a Spell/Trap, until you have a
##                       face-up defence monster and a Set Spell/Trap, they have a card, a monster is in attack position
##                       and you hold the prompt (at most 400 answers)
##   duel:custom=<codes> debug only: a duel of two 40-card decks cycling through the codes, answers not saved
##   duel:seekpile=<kind>[=<name>]  plays on until that pile of yours offers an action (activating <name> when offered)
##   duel:seekprompt=<type>  also stops at an answer window of that prompt type (15 card, 16 chain, 18 place, …)
##   duel:activate=<name>  answers your prompt with that card's activation, then plays on to your next Main Phase prompt
##   duel:focus=<key>    debug only: puts the focus on a place ("p:1:grave", "h:3", "z:0:4:2", "r:0"; "random": the
##                       first randomized card in your hand; "defence": your first face-up defence monster; "act:Set":
##                       your first card offering that action; "noact": your first hand card with only Inspect)
##   duel:redeal=<n>     debug only: restarts the duel with n cards in your opening hand (not saved in the run)
##   duel:handover       debug only: starts handing your prompt over again (busy board, no window yet); after hosthang
##                       it stays in that gap
##   duel:deal / duel:do / duel:seekui   prompt-screen set-ups (probe_prompts.gd)
##   mouse:x,y  click:x,y  rclick:x,y  mousedown:x,y  mouseup:x,y  drag:x1,y1>x2,y2  wheel:up|down  key:<name>  keydown: keyup: keyecho:  type:<text>
##   mode:pad|desk  hotkeys:check   desk mode input (probe_input.gd); tap:<step> sends one without the 0.25 s wait.
##                       A pad step (a, right, hold:…) selects pad mode as a real pad press does.
## Every step is printed ("probe: <step> (<screen class>)"). A shot waits for the next drawn frame; when the window does
## not draw (covered by a full-screen app on macOS) it draws the frame itself.

var _no_draw := false
var _frames := {}
var _duel_steps: ProbeDuel
var _prompt_steps: ProbePrompts


func _ready() -> void:
	var script := OS.get_environment("YGO_PROBE")
	if script == "":
		return
	# The probe's own Game (probe_game.gd: the fail:<action> hook), swapped in before anything uses the autoload.
	Game.set_script(load("res://scripts/probe_game.gd"))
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
		elif step.begins_with("until:") or step.begins_with("modal:"):
			var want := step.substr(step.find(":") + 1)
			var deadline := Time.get_ticks_msec() + 20000
			while Time.get_ticks_msec() < deadline and not _matches(step.begins_with("modal:"), want):
				await get_tree().process_frame
			if not _matches(step.begins_with("modal:"), want):
				push_error("probe: %s timed out after 20 s (screen %s)" % [step, _name(Pad.screen)])
				_quit(1)
				return
		elif step.begins_with("cmd:"):
			var parts := step.substr(4).split("=", true, 1)
			await Game.command(parts[0], _value(parts[1]) if parts.size() > 1 else null)
		elif step.begins_with("device:"):
			# A device preference (handheld-device.json, e.g. device:ygo-deck-stacks="1" for Stack Duplicate Cards).
			var dv := step.substr(7).split("=", true, 1)
			GameSettings.set_device(dv[0], _value(dv[1]))
		elif step.begins_with("settings:"):
			var kv := step.substr(9).split("=", true, 1)
			GameSettings.put(kv[0], _value(kv[1]))
			await GameSettings.save({})
		elif step.begins_with("fault:"):
			# Debug fault hooks (fix round 2): fault:read=<text> any card picture file whose path contains it reads as
			# broken (fault:read=cards-hd/ breaks every HD scan); fault:facesave every composed face fails to save;
			# fault:facecorrupt every composed face is saved broken (its read fails, it is made again).
			var what := step.substr(6)
			if what.begins_with("read="):
				Backend.cards.fault.append(what.substr(5))
			elif what == "facesave":
				FaceDisk.fault_save = true
			elif what == "facecorrupt":
				FaceDisk.fault_corrupt = true
			elif what == "facehold":
				Game.faces().hold = true
			elif what == "facego":
				Game.faces().hold = false
			elif what == "nodonor":
				Game.faces().fault_nodonor = true
		elif step.begins_with("pixel:"):
			PixelArt.set_mode(step.substr(6), get_tree())
		elif step.begins_with("fps:"):
			# Frame time with no cap and no vsync (the Pixel look's cost: compare the same screen per mode).
			var cap := Engine.max_fps
			var vsync := DisplayServer.window_get_vsync_mode()
			Engine.max_fps = 0
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			await get_tree().create_timer(0.5).timeout
			var f0 := Engine.get_frames_drawn()
			var t0 := Time.get_ticks_usec()
			await get_tree().create_timer(float(step.substr(4))).timeout
			var frames := Engine.get_frames_drawn() - f0
			print("probe: %d frames, %.3f ms per frame (pixel look %s)" % [frames, (Time.get_ticks_usec() - t0) / 1000.0 / maxi(frames, 1), PixelArt.mode()])
			Engine.max_fps = cap
			DisplayServer.window_set_vsync_mode(vsync)
		elif step == "framewatch:on":
			# The longest frame from here to framewatch:off (main-thread stalls: loads, uploads).
			_frames = {"last": Time.get_ticks_usec(), "max": 0, "n": 0, "over": 0}
			if not get_tree().process_frame.is_connected(_frame_tick):
				get_tree().process_frame.connect(_frame_tick)
		elif step == "framewatch:off":
			get_tree().process_frame.disconnect(_frame_tick)
			print("probe: %d frames, longest %.1f ms, %d over 20 ms" % [_frames.n, _frames.max / 1000.0, _frames.over])
		elif step.begins_with("duelfail:"):
			Backend.fail_methods.append_array(step.substr(9).split(","))
		elif step == "hosthang":
			# Debug: the game engine stops answering but stays alive (SIGSTOP), so the request watchdog must notice.
			OS.execute("kill", ["-STOP", str(Backend._pid)])
		elif step == "hoststop":
			# Debug: the game engine (host.mjs) stops now, as if it crashed; its campaign process follows it.
			OS.kill(Backend._pid)
			Backend._pid = -1  # Godot reaped it in kill(); asking about it again is an error
		elif step == "windowmode:apply":
			# The saved full screen choice applied as at start (probe runs skip it at start: they keep their window).
			WindowMode.apply_saved(get_tree(), true)
		elif step == "padmode:exported":
			# An exported Windows build's input rules with a joypad connected: keyboard/mouse shows the banner.
			Pad.desktop_banner = true
			Pad.assume_joypad = true
		elif step == "banner:key":
			# A key press as the Ally's pad sends it in Desktop mode (goes through Pad's own handling).
			var k := InputEventKey.new()
			k.keycode = KEY_DOWN
			k.pressed = true
			Pad.handle_real(k)
		elif step == "banner:touch":
			# A screen touch as Godot turns it into a mouse click (emulated device): must not show the banner.
			var m := InputEventMouseButton.new()
			m.device = InputEvent.DEVICE_ID_EMULATION
			m.button_index = MOUSE_BUTTON_LEFT
			m.pressed = true
			Pad.handle_real(m)
		elif step == "banner:joy":
			var j := InputEventJoypadButton.new()
			j.button_index = JOY_BUTTON_GUIDE  # unmapped: only marks gamepad input
			j.pressed = false
			Pad.handle_real(j)
		elif step == "fitcheck":
			ProbeFit.run()
		elif step.begins_with("summary:"):
			for n in get_tree().root.find_children("*", "", true, false):
				if n is PackSummary and not n.groups.is_empty():
					n.groups[mini(1, n.groups.size() - 1)].cards[0].id = int(step.substr(8))
					n.show_page(n.page, false)
		elif step.begins_with("gallery:"):
			# Task 8F evidence: every duelist's Duel Links art in one kind of frame (ProbeGallery); "gallery:off" closes it.
			# find_children's type filter does not match script classes: test each root child instead.
			for g in get_tree().root.get_children():
				if g is ProbeGallery:
					g.queue_free()
			if step.substr(8) != "off":
				ProbeGallery.open(get_tree().root, step.substr(8))
		elif step == "device":
			# What the build runs on: OS, renderer, GPU, window, the controllers Godot sees and the audio driver.
			var pads := []
			for id in Input.get_connected_joypads():
				pads.append("%d %s (%s)" % [id, Input.get_joy_name(id), Input.get_joy_guid(id)])
			print("probe: device %s, %s %s, %s, window %s mode %d, screen %s scale %.2f at %.0f Hz (vsync %d, max fps %d), audio %s, controllers %s" % [
				OS.get_name(), RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(),
				RenderingServer.get_video_adapter_api_version(), DisplayServer.window_get_size(), DisplayServer.window_get_mode(),
				DisplayServer.screen_get_size(), DisplayServer.screen_get_scale(), DisplayServer.screen_get_refresh_rate(),
				DisplayServer.window_get_vsync_mode(), Engine.max_fps, AudioServer.get_driver_name(), pads])
		elif step == "decodes":
			print("probe: %d card picture decode job(s) started so far" % Backend.cards.decodes)
		elif step == "texmem":
			var cache: Array = Backend.card_cache()
			print("probe: texture memory %.1f MB (video memory %.1f MB), card cache %d textures %.1f MB" % [
				Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, cache[0], cache[1] / 1048576.0])
		elif step.begins_with("shop:focus="):
			# Debug: the shop's focus on a part ("tour", "scorecard", "relics", "keeper", "strip", "item:<stock index>").
			var f := step.substr(11).split(":")
			if Pad.screen is ShopScreen:
				Pad.screen.focus = {"kind": f[0], "index": int(f[1]) if f.size() > 1 else -1}
				Pad.screen._apply_focus()
		elif step.begins_with("fail:"):
			Game.set("fail_next", step.substr(5))
		elif step.begins_with("failafter:"):
			Game.set("fail_after", step.substr(10))
		elif step.begins_with("hold:"):
			Pad.inject_hold(step.substr(5), true)
		elif step.begins_with("release:"):
			Pad.inject_hold(step.substr(8), false)
		elif step == "duel:playaim":
			await ProbeAim.new(get_tree()).run()
		elif step.begins_with("duel:") and ProbePrompts.handles(step.substr(5)):
			if _prompt_steps == null:
				_prompt_steps = ProbePrompts.new(get_tree())
			await _prompt_steps.run(step.substr(5))
		elif step.begins_with("duel:"):
			if _duel_steps == null:
				_duel_steps = ProbeDuel.new(get_tree())
			await _duel_steps.run(step.substr(5))
		elif step.begins_with("tap:") and ProbeInput.handles(step.substr(4)):
			await ProbeInput.run(step.substr(4), get_tree())
		elif step.begins_with("tap:"):
			Pad.inject(step.substr(4))
		elif ProbeInput.handles(step):
			await ProbeInput.run(step, get_tree())
			await get_tree().create_timer(0.25).timeout
		elif step == "quit":
			_quit(0)
			return
		else:
			Pad.inject(step)
			await get_tree().create_timer(0.25).timeout

func _frame_tick() -> void:
	var now := Time.get_ticks_usec()
	var dt: int = now - int(_frames.last)
	_frames.last = now
	_frames.n += 1
	_frames.max = maxi(_frames.max, dt)
	if dt > 20000:
		_frames.over += 1

## The audio server lets go of a stream only on a later mix; quitting while one plays leaks it. The host goes first (as
## on a window close), so requests still on their way are answered before the screens are freed.
func _quit(code: int) -> void:
	print("probe: %d card picture decode job(s) started" % Backend.cards.decodes)
	Backend.shutdown()
	Sfx.release()
	Music.release()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(code)

static func _name(n: Object) -> String:
	return n.get_script().get_global_name() if n and n.get_script() else ""

## until: the active screen is of that class; modal: its top dialog is.
func _matches(dialog: bool, want: String) -> bool:
	if not dialog:
		return _name(Pad.screen) == want
	var list = Pad.screen.get("modals") if Pad.screen else null
	if list is Array and not list.is_empty():
		return _name(list[-1]) == want
	var one = Pad.screen.get("_dialog") if Pad.screen else null
	return one != null and is_instance_valid(one) and _name(one) == want

## A cmd / settings value: JSON when it parses (whole numbers as integers, as the client sends them), else the text.
static func _value(text: String) -> Variant:
	# JSON.new().parse reports a failure by its result, without logging an error ("935yamiyugilvl6" is text).
	var json := JSON.new()
	if text == "" or json.parse(text) != OK:
		return text
	return _ints(json.data)

static func _ints(v: Variant) -> Variant:
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		return v.map(func(x): return _ints(x))
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _ints(v[k])
		return out
	return v
