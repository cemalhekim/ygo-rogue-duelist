# Handheld client (Godot 4)

A controller-only client for the ROG Ally. The UI is rewritten in Godot 4; the game itself is unchanged.

```
godot/            Godot 4.7 project: screens, controller input, focus, springs, sounds
  scripts/backend.gd   starts the host and calls it (await Backend.campaign("init"), Backend.duel(...))
  scripts/pad.gd       controller input router: repeat 300/100 ms, stick hysteresis, rumble, input lock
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

Node and Python 3 must be on PATH. `YGO_REPO`, `YGO_NODE`, `YGO_PYTHON` and `YGO_SAVES` override what the client uses.

## Windows build (ROG Ally)

Needs on the build machine: Godot 4.7.2 with the 4.7.2 Windows export templates, Node and npm, Python 3.11+, network.

```
python3 handheld/tools/build_windows.py      # export + assemble ~/Workspace/Personal/_build/ygo-handheld-win
python3 handheld/tools/deploy_ally.py        # send what changed to C:\Games\YGO Handheld on the Ally
```

`build_windows.py` exports the "Windows Desktop" preset headless with the release template, copies what the game reads
at runtime into `game\`, adds the official Node.js Windows x64 build (`--node`, default: the version of `node` on the
build machine) and the official Python embeddable package (`--python`, default 3.14.10), both downloaded once into
`~/Workspace/Personal/_build/cache` and checked against the SHA-256 nodejs.org / python.org publish, and writes
`manifest.json` (every file with size and SHA-256, plus version, commit, Godot/Node/Python versions). Running it again
only copies what changed and drops files that left the build. `--skip-export` keeps the staged `.exe`.

Installed layout on the Ally:

```
C:\Games\YGO Handheld\
  YGO Handheld.exe      the game (Godot release export, .pck embedded)
  game\                 pruned repo: the 49 root campaign modules (import closure of campaign_host.py and
                        android/mobile_backend.py), android\mobile_backend.py, data\*.json (not cards.json) and
                        data\decks, android\web\*.js + content/engine-data/scripts/package/build.json + vendor\ (ocgcore)
                        + sound\ + textures\ + assets\, assets\music\*.mp3, handheld\host, handheld\assets, VERSION
  runtime\node\node.exe Node.js (backend.gd starts game\handheld\host\host.mjs with it)
  runtime\python\       Python embeddable (backend.gd passes it to the host as YGO_PYTHON; campaign_host.py puts the
                        game folder on sys.path itself, so python314._pth stays as shipped)
  tools\                helpers (below) and the Hydra entry tool
  manifest.json         what the last deploy installed
```

In a packaged build `backend.gd` finds `game\` and both runtimes next to the `.exe` without environment variables;
environment overrides still win, and a checkout run is unchanged.

**Saves** live in `%APPDATA%\Godot\app_userdata\YGO Rogue Duelist Handheld\saves` (Godot's user data folder; the
device settings file and the composed randomized card faces are in there too). The install folder holds no saves, and a
deploy never writes or deletes anything in the user data folder, so updating or even reinstalling the game keeps them.
Godot's log is `%APPDATA%\Godot\app_userdata\YGO Rogue Duelist Handheld\logs\godot.log`.

**Updating**: change the code, `build_windows.py`, then `deploy_ally.py`. The deploy compares the Ally's files with
the manifest and sends only new or changed files (one tar.gz over scp, unpacked and SHA-256-checked on the Ally, then
the Ally's `manifest.json` is replaced); files of the previous build that are gone are removed, nothing else is deleted.
The first deploy and `--verify` hash every file on the Ally instead of trusting its manifest, so files copied there by
other means are not sent again. `--dry-run` only lists what would be sent. It refuses to run while the game is open, and
keeps a Start menu and a Desktop shortcut "YGO Rogue Duelist (Handheld)". SSH target: `--host cemal@100.92.201.75`.

The game starts full screen (project setting), uses the Ally's controller through Windows (XInput) and plays sound
through the default audio driver (WASAPI).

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

`C:\Tools\ygo-handheld-hydra-entry.ps1` (put there by every deploy) adds the custom game "Yu-Gi-Oh! Rogue Duelist
(Handheld)" pointing at `C:\Games\YGO Handheld\YGO Handheld.exe`, with the artwork of the web version's entry
(`%APPDATA%\hydralauncher\Assets\custom-games\ygo-rogue-*.png`). Quit Hydra first (tray icon > Quit), then:

```
powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1
```

It refuses while Hydra runs, copies `%APPDATA%\hydralauncher\hydra-db` to `hydra-db.bak-<timestamp>`, writes only its
own record (key `custom:5d0c7a3e-9b1f-4c62-8e2a-7f1d2c4b6a90`) in the `games` and `gameShopAssets` sublevels with the
bundled Node and classic-level (`tools\hydra\add-entry.mjs`), and prints it as read back. Running it again corrects the
same entry (play time kept). Over SSH from the Mac:
`ssh cemal@100.92.201.75 "powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1"`.
To refresh the entry after moving the game, run it again. `-DbPath <copy of hydra-db>` tries it on a copy.
