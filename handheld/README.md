# Handheld client (Godot 4)

A client for the ROG Ally, played with its controller or, since the keyboard and mouse plan, with a mouse and keyboard (a controller is no longer required). The UI is rewritten in Godot 4; the game itself is unchanged. Controls: [docs/HANDHELD-CONTROLS.md](../docs/HANDHELD-CONTROLS.md) (section 8 for mouse and keyboard).

```
godot/            Godot 4.7 project: screens, controller / mouse / keyboard input, focus, springs, sounds
  scripts/backend.gd   starts the host and calls it (await Backend.campaign("init"), Backend.duel(...))
  scripts/pad.gd       controller input router: repeat 300/100 ms, stick hysteresis, rumble, input lock
  scripts/pointer.gd   the mouse in desk mode; scripts/hotkeys.gd the keyboard table (Settings > Hotkeys rebinds it)
  scripts/probe.gd     scripted test runs: YGO_PROBE="wait:3;right;a;shot:/tmp/x.png;quit"
  export_presets.cfg   Windows x86_64 export (release template, .pck embedded in the .exe)
host/host.mjs     translation layer: duel engine + CPU (android/web/duel.js) in Node,
host/campaign_host.py   campaign rules (android/mobile_backend.dispatch) in CPython, JSON lines both ways
tools/build_windows.py  Windows build in a staging folder outside the repo
tools/deploy_ally.py    installs / updates that build on the ROG Ally over SSH
tools/ally/             PowerShell helpers that ship with the build (tools\ on the Ally), Hydra entry tool
```

The controls follow `docs/HANDHELD-CONTROLS.md`. Saves go to `YGO_SAVES`, or by default to Godot's user data folder.

## Development

```
cd handheld/godot && godot --path . --windowed --resolution 1280x720
```

A fresh clone first needs the generated game data (`android/web/content.json`, `build.json`, `assets/`; not in git):
`uv run --with pillow python tools/build_android.py --sync-only`. Run it again after pulling a new game version.

Node and Python 3 must be on PATH. `YGO_REPO`, `YGO_NODE`, `YGO_PYTHON` and `YGO_SAVES` override what the client uses.

## Windows build (ROG Ally)

Needs on the build machine: Godot 4.7.2 with the 4.7.2 Windows export templates, Node and npm, Python 3.11+, network.

```
python3 handheld/tools/build_windows.py      # export + assemble ~/Workspace/Personal/_build/ygo-handheld-win
python3 handheld/tools/deploy_ally.py        # send what changed to C:\Games\YGO Handheld on the Ally
```

`build_windows.py` exports the "Windows Desktop" preset headless with the release template, copies what the game reads
at runtime into `game\`, adds the official Node.js Windows x64 build (`--node`, pinned default 26.8.2) and the
official Python embeddable package (`--python`, pinned default 3.14.10), both downloaded once into
`~/Workspace/Personal/_build/cache` and checked against the SHA-256 nodejs.org / python.org publish, and writes
`manifest.json` (every file with size and SHA-256, plus version, commit, Godot/Node/Python versions). Running it again
only copies what changed and drops files the previous manifest listed that left the build; it refuses a non-empty
`--out` folder that holds no manifest of this build. `--skip-export` keeps the staged `.exe`.

Font licences: the game's pixel fonts (`godot/fonts/Jersey10HH.ttf`, `PixelifySansHH.ttf`, modified SIL OFL 1.1
fonts) travel with their licence texts. The export preset's include filter (`fonts/*-OFL.txt`) puts
`Jersey10-OFL.txt` and `PixelifySans-OFL.txt` into the .pck, and `build_windows.py` copies them next to the exe as
`licenses\fonts\<name>`.
The fonts are rebuilt deterministically by `godot/fonts/src/patch_fonts.py` (see its header).

Installed layout on the Ally:

```
C:\Games\YGO Handheld\
  YGO Handheld.exe      the game (Godot release export, .pck embedded)
  game\                 pruned repo: the root campaign modules (import closure of campaign_host.py and
                        android/mobile_backend.py), android\mobile_backend.py, data\*.json (not cards.json) and
                        data\decks, android\web\*.js + content/engine-data/scripts/package/build.json + vendor\ (ocgcore)
                        + sound\ + textures\ + assets\ (without *.m4a, *.mp4 and cards-thumb\, which the client cannot
                        use or never reads), assets\music\*.mp3, handheld\host, handheld\assets, VERSION
  runtime\node\node.exe Node.js (backend.gd starts game\handheld\host\host.mjs with it)
  runtime\python\       Python embeddable (backend.gd passes it to the host as YGO_PYTHON; campaign_host.py puts the
                        game folder on sys.path itself, so python314._pth stays as shipped)
  tools\                helpers (below) and the Hydra entry tool
  manifest.json         what the last deploy installed
```

The install folder must be writable by the user who plays: the campaign writes `game\runtime\…` (each duel's
puzzle), `game\temp\…` (tag duels) and Python's `__pycache__` there. `C:\Games` is; `C:\Program Files` would not be.

In a packaged build `backend.gd` finds `game\` and both runtimes next to the `.exe` without environment variables;
environment overrides still win, and a checkout run is unchanged.

**Saves** live in `%APPDATA%\Godot\app_userdata\YGO Rogue Duelist Handheld\saves` (Godot's user data folder; the
device settings file and the composed randomized card faces are in there too). The install folder holds no saves, and a
deploy never writes or deletes anything in the user data folder, so updating or even reinstalling the game keeps them.
Godot's log is `%APPDATA%\Godot\app_userdata\YGO Rogue Duelist Handheld\logs\godot.log`.

**One game at a time**: a second start (a double launch from a shortcut) finds the lock `instance.lock` in the saves
folder, asks Windows to bring the running game to the front and exits before it starts anything. A lock counts as
held only while its process is alive and is this game's executable (tasklist / ps); otherwise (a crashed game) it is
taken over at once. The running game also refreshes the lock every 3 s, the fallback when the system cannot be asked.

**Engine stopped**: if the engine (host + campaign process) stops or never gets ready (30 s), the game shows "The game
engine stopped. Press A to restart the game." above every screen: A starts a fresh game process (title screen), B
quits. Nothing waits for an engine that is gone. A crashed game also never leaves
node/python behind: the host exits when the game's pipe closes or when no game connects within 30 s.

**Updating**: change the code, `build_windows.py`, then `deploy_ally.py`. The deploy compares the Ally's files with
the manifest and sends only new or changed files (one tar.gz over scp, unpacked and SHA-256-checked on the Ally, then
the Ally's `manifest.json` is replaced); files of the previous build that are gone are removed, nothing else is deleted.
The first deploy and `--verify` hash every file on the Ally instead of trusting its manifest, so files copied there by
other means are not sent again. `--dry-run` only lists what would be sent. It refuses to run while the game is open, and
keeps a Start menu and a Desktop shortcut "YGO Rogue Duelist". SSH target: `--host user@ally` or `YGO_ALLY_HOST`.

The game starts full screen (project setting; F11 or Alt+Enter toggles it and the choice is remembered), uses the Ally's controller through Windows (XInput) and plays sound
through the default audio driver (WASAPI). The exe carries the game's icon and version (export preset, written by
Godot itself; `build_windows.py` exports from a temporary copy of the project whose preset carries `VERSION`, so
the tracked `export_presets.cfg` is never rewritten by a build).

Upstream's AGENTS.md rule that the native Windows desktop version is deprecated is about the old Shadow Run launcher
build; it does not cover this fork's `handheld/` Godot build.

### Controller on the ROG Ally

The game reads the built-in pad as an XInput controller. Armoury Crate decides what the pad sends: for apps it does not
know as games it stays in Desktop mode, where the pad acts as keyboard and mouse (D-pad = arrow keys, A = Enter, …,
plus Windows shortcuts such as screen recording). The game then shows a banner saying so; the keys still work (they
are the desk mode's keys), and the banner goes as soon as gamepad input arrives or a real mouse clicks. Two supported fixes, either is enough:

1. Add `C:\Games\YGO Handheld\YGO Handheld.exe` to Armoury Crate's Game Library (Armoury Crate SE → Game Library →
   add / scan): it then switches the pad to Gamepad mode whenever the game is in front.
2. Command Center (the button left of the screen) → Control Mode → Gamepad, before or while playing.

`tools\ally-gamepad-mode.ps1` is an **untested experiment** (not used by the game): it asks the controller itself
to switch to gamepad mode with the HID feature report the open-source G-Helper sends to the Ally (`5A D1 01 01 01`).
Without `-Apply` it only lists the matching HID interface. `-Apply [-Mode Gamepad|WASD|Mouse]` sends it; Armoury
Crate may switch the pad back. `tools\xinput-state.ps1` prints whether Windows sees an XInput controller and its
packet counter, before and after.

### Helpers on the Ally (`C:\Games\YGO Handheld\tools`)

Programs started over SSH run in session 0 and are invisible. `run-interactive.ps1 -Script <ps1> [-Arguments '…']`
runs a script on the user's desktop through a one-off scheduled task (Interactive principal, removed afterwards). With
it: `launch.ps1 [-EnvFile <NAME=VALUE lines>] [-LogFile <path>]` starts the game, `close.ps1` closes it like its close
button (the host and the campaign process exit with it), `screenshot.ps1 -Out <png>` captures the screen,
`windows.ps1 -Out <txt>` lists the visible windows, `foreground.ps1 -Out <txt>` says what is in front. Over SSH, run
PowerShell with `-ExecutionPolicy Bypass` (script execution is disabled on the Ally by default).

A probe run on the device: write an env file with `YGO_SAVES=<fresh folder>` and `YGO_PROBE=<steps>` (see
`godot/scripts/probe.gd`; `device` prints GPU, screen, refresh rate, audio driver and controllers; `fps:` and
`framewatch:` measure frame times), then `run-interactive.ps1 -Script …\tools\launch.ps1 -Arguments "-EnvFile <file>
-LogFile <log>"`.

### Hydra Launcher entry

`C:\Tools\ygo-handheld-hydra-entry.ps1` (put there by every deploy) adds the custom game "Yu-Gi-Oh! Rogue Duelist" pointing at `C:\Games\YGO Handheld\YGO Handheld.exe`, with the artwork of the web version's entry
(`%APPDATA%\hydralauncher\Assets\custom-games\ygo-rogue-*.png`). Quit Hydra first (tray icon > Quit), then:

```
powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1
```

It refuses while any Hydra process runs, copies `%APPDATA%\hydralauncher\hydra-db` to
`hydra-db.bak-ygohandheld-<timestamp>`, writes only its own record (key `custom:5d0c7a3e-9b1f-4c62-8e2a-7f1d2c4b6a90`)
in the `games` and `gameShopAssets` sublevels with the bundled Node and classic-level (`tools\hydra\add-entry.mjs`,
dependencies pinned by `handheld/tools/ally/hydra/package-lock.json`, installed with `npm ci`), and prints it as read
back. Running it again corrects the same entry (play time kept). Over SSH from the Mac:
`ssh user@ally "powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1"`.

- `-Show [-Keys custom:<id>,…]` prints only the named records of those two sublevels (default: this entry); schema
  checks are done this way on the device, never by copying the database elsewhere (it holds account data).
- `-Icon <png>` sets the entry's icon (copied into the artwork folder; default `ygo-rogue-icon-pixel.png` from the game folder or the artwork folder, so a rerun keeps it); cover, logo and hero stay.
- `-Remove` takes the entry out again (with a backup first).
- `-RemoveKey custom:<uuid>` removes another custom entry by its exact key from `games`, `gameShopAssets` and (if a record with that key exists) `downloads`; artwork and game files are never touched.
- Undo by hand: quit Hydra, rename `hydra-db`, copy a `hydra-db.bak-ygohandheld-<timestamp>` folder back as `hydra-db`.
- Backups are never deleted automatically; `-PruneBackups` deletes this tool's own backups except the newest three.
- `-DbPath <copy of hydra-db>` works on a copy.
