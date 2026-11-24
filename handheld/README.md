# Handheld client (Godot 4)

A controller-only client for the ROG Ally. The UI is rewritten in Godot 4; the game itself is unchanged.

```
godot/            Godot 4.7 project: screens, controller input, focus, springs, sounds
  scripts/backend.gd   starts the host and calls it (await Backend.campaign("init"), Backend.duel(...))
  scripts/pad.gd       controller input router: repeat 300/100 ms, stick hysteresis, rumble, input lock
  scripts/probe.gd     scripted test runs: YGO_PROBE="wait:3;right;a;shot:/tmp/x.png;quit"
host/host.mjs     translation layer: duel engine + CPU (android/web/duel.js) in Node,
host/campaign_host.py   campaign rules (android/mobile_backend.dispatch) in CPython, JSON lines both ways
```

The controls follow `docs/HANDHELD-CONTROLS.md`. Saves go to `YGO_SAVES`, or by default to Godot's user data folder.

Run on a development machine:

```
cd handheld/godot && godot --path . --windowed --resolution 1280x720
```

Node and Python 3 must be on PATH.
