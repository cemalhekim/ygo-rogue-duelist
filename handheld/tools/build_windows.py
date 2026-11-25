"""Windows build of the handheld client for the ROG Ally, assembled in a staging folder outside the repo.

    python3 handheld/tools/build_windows.py [--out DIR] [--cache DIR] [--node 26.8.2] [--python 3.14.10] [--skip-export]

Layout of the staging folder (deployed as it is to C:\\Games\\YGO Handheld by deploy_ally.py):

    YGO Handheld.exe        Godot release export, the .pck embedded (export preset "Windows Desktop")
    game\\                   what the host, the campaign and the client read at runtime (a pruned copy of the repo)
    runtime\\node\\node.exe   official Node.js Windows x64 build (backend.gd starts handheld\\host\\host.mjs with it)
    runtime\\python\\         official Python embeddable package (backend.gd hands it to the host as YGO_PYTHON)
    tools\\                 PowerShell helpers for the Ally (handheld/tools/ally: desktop start over SSH, screenshot, close)
                            and the Hydra Launcher entry tool (tools\\hydra, classic-level from npm, each package's
                            LICENSE file beside it)
    licenses\\               the Godot engine's licence and its third-party notices (godot\\), the fonts' OFL texts
    manifest.json           every file above with size and SHA-256, plus the versions it was built from

Node and Python are downloaded from nodejs.org / python.org into the cache folder once and checked against the SHA-256
the site publishes. Building again updates only what changed and drops files that are no longer part of the build.
"""
from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
WEB = REPO / 'android/web'
EXE = 'YGO Handheld.exe'
PRESET = 'Windows Desktop'
DEFAULT_OUT = Path.home() / 'Workspace/Personal/_build/ygo-handheld-win'
DEFAULT_CACHE = Path.home() / 'Workspace/Personal/_build/cache'
# Pinned runtimes (the versions installed on the Ally and verified there); change them on purpose only.
DEFAULT_NODE = '26.8.2'
DEFAULT_PYTHON = '3.14.10'
NAME = 'YGO Rogue Duelist Handheld'
HYDRA = REPO / 'handheld/tools/ally/hydra'
SKIP_NAMES = {'.DS_Store', 'Thumbs.db'}


# ---- the game folder: exactly what is read at runtime ----

def campaign_modules() -> list[str]:
    """Root modules the campaign imports: the import closure of campaign_host.py and android/mobile_backend.py, followed
    through every import statement (function-level ones too) and __import__('name') calls."""
    local = {p.stem for p in REPO.glob('*.py')}
    seen: set[str] = set()
    todo = [REPO / 'handheld/host/campaign_host.py', REPO / 'android/mobile_backend.py']
    while todo:
        tree = ast.parse(todo.pop().read_text(encoding='utf8'))
        names = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                names |= {a.name.split('.')[0] for a in node.names}
            elif isinstance(node, ast.ImportFrom) and node.module and node.level == 0:
                names.add(node.module.split('.')[0])
            elif isinstance(node, ast.Call) and getattr(node.func, 'id', '') == '__import__' and node.args \
                    and isinstance(node.args[0], ast.Constant):
                names.add(str(node.args[0].value).split('.')[0])
        for name in sorted(names & local - seen):
            seen.add(name)
            todo.append(REPO / f'{name}.py')
    return sorted(f'{n}.py' for n in seen)


def tree(rel: str, pattern: str = '*') -> list[str]:
    root = REPO / rel
    return sorted(p.relative_to(REPO).as_posix() for p in root.rglob(pattern)
                  if p.is_file() and p.name not in SKIP_NAMES and '__pycache__' not in p.parts)


def game_files() -> list[str]:
    files = ['VERSION', 'android/mobile_backend.py', *campaign_modules()]
    # Campaign data: the same set the web edition bundles for its Python (tools/build_android.py, campaign-files.json).
    files += [p for p in tree('data', '*.json') if p.count('/') == 1 and p != 'data/cards.json']
    files += tree('data/decks')
    # Duel engine and CPU (host.mjs imports android/web/duel.js and its modules, ocgcore in vendor/, the JSON it reads);
    # the client reads the web's config modules (music-config.js, …), sounds, textures and assets.
    files += [p for p in tree('android/web', '*.js') if p.count('/') == 2]
    files += [f'android/web/{n}' for n in ('package.json', 'content.json', 'engine-data.json', 'scripts.json', 'build.json')]
    for sub in ('vendor', 'sound', 'textures'):
        files += tree(f'android/web/{sub}')
    # Web assets, less what the Godot client cannot use: AAC music and MP4 videos (no decoder; music comes from
    # assets/music/*.mp3) and the web's small card thumbnails (nothing in the client, host or campaign reads them).
    files += [p for p in tree('android/web/assets') if not p.endswith(('.m4a', '.mp4'))
              and not p.startswith('android/web/assets/cards-thumb/')]
    # Music: Godot has no AAC decoder, so music.gd plays the repo's assets/music/<track>.mp3.
    files += tree('assets/music', '*.mp3')
    files += ['handheld/host/host.mjs', 'handheld/host/duel_extras.mjs', 'handheld/host/campaign_host.py']
    files += tree('handheld/assets')
    missing = [f for f in files if not (REPO / f).is_file()]
    if missing:
        sys.exit(f'build_windows: missing in the repo: {missing[:10]}')
    return sorted(set(files))


# ---- downloads ----

def fetch(url: str, dest: Path) -> Path:
    if not dest.exists():
        print(f'download {url}')
        part = dest.with_name(dest.name + '.part')
        with urllib.request.urlopen(url, timeout=120) as r, open(part, 'wb') as f:
            shutil.copyfileobj(r, f)
        part.replace(dest)
    return dest


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def checked(path: Path, expected: str) -> Path:
    got = sha256(path)
    if got != expected.lower():
        path.rename(path.with_name(path.name + '.bad'))
        sys.exit(f'build_windows: {path.name} SHA-256 {got} does not match the published {expected}')
    print(f'verified {path.name} sha256 {got}')
    return path


def node_zip(version: str, cache: Path) -> Path:
    name = f'node-v{version}-win-x64.zip'
    base = f'https://nodejs.org/dist/v{version}/'
    with urllib.request.urlopen(base + 'SHASUMS256.txt', timeout=60) as r:
        sums = dict(reversed(line.split()) for line in r.read().decode().splitlines() if line.strip())
    return checked(fetch(base + name, cache / name), sums[name])


def python_zip(version: str, cache: Path) -> Path:
    name = f'python-{version}-embed-amd64.zip'
    api = 'https://www.python.org/api/v2/downloads'
    with urllib.request.urlopen(f'{api}/release/?name=Python%20{version}', timeout=60) as r:
        release = json.load(r)[0]['resource_uri'].rstrip('/').rsplit('/', 1)[1]
    with urllib.request.urlopen(f'{api}/release_file/?release={release}', timeout=60) as r:
        entry = next(f for f in json.load(r) if f['url'].endswith('/' + name))
    return checked(fetch(entry['url'], cache / name), entry['sha256_sum'])


def hydra_modules(cache: Path) -> tuple[dict[str, Path], dict[str, str]]:
    """classic-level (Hydra's LevelDB binding) and its dependencies, installed with `npm ci` from the committed
    handheld/tools/ally/hydra/package-lock.json into the cache: (staged path -> file, {package: version}). Only what runs
    is staged: package.json and JavaScript files, and the win32-x64 prebuilt binary (no sources, docs or typings;
    napi-macros only builds the binding)."""
    lock = (HYDRA / 'package-lock.json').read_bytes()
    prefix = cache / f'hydra-modules-{hashlib.sha256(lock).hexdigest()[:12]}'
    if not (prefix / 'node_modules/classic-level/package.json').exists():
        prefix.mkdir(parents=True, exist_ok=True)
        for name in ('package.json', 'package-lock.json'):
            shutil.copyfile(HYDRA / name, prefix / name)
        subprocess.run(['npm', 'ci', '--ignore-scripts', '--no-audit', '--no-fund'], cwd=prefix, check=True)
    versions = {k.removeprefix('node_modules/'): v['version'] for k, v in json.loads(lock)['packages'].items() if k}
    modules = prefix / 'node_modules'
    result = {}
    for p in sorted(modules.rglob('*')):
        rel = p.relative_to(modules).as_posix()
        package = rel.split('/')[0]
        runs = rel.endswith(('.js', '.cjs', '.mjs', '/package.json')) or rel.endswith('/prebuilds/win32-x64/classic-level.node')
        # Each package's own licence file (its top folder) travels with it.
        runs = runs or (rel.count('/') == 1 and re.match(r'(?i)(licen[cs]e|copying)', rel.split('/')[1]) is not None)
        if p.is_file() and runs and package in versions and package != 'napi-macros' and '/deps/' not in rel \
                and '/test/' not in rel and '/prebuilds/' not in rel.replace('/prebuilds/win32-x64/', '/'):
            result[f'tools/hydra/node_modules/{rel}'] = p
    return result, versions


def godot_licence(godot: str, cache: Path) -> Path:
    """The Godot engine's licence text and its third-party notices (Engine.get_license_text, get_copyright_info,
    get_license_info), printed by the same Godot that exports the exe, into the cache: licenses\\godot\\LICENSE.txt."""
    script = '\n'.join([
        'extends SceneTree', 'func _init() -> void:',
        '\tvar out := Engine.get_license_text() + "\\n\\nThird-party components\\n"',
        '\tfor c in Engine.get_copyright_info():',
        '\t\tout += "\\n" + str(c.name) + "\\n"',
        '\t\tfor part in c.parts:',
        '\t\t\tout += "  Files: %s\\n  Copyright: %s\\n  License: %s\\n" % [", ".join(part.files), "; ".join(part.copyright), part.license]',
        '\tvar info := Engine.get_license_info()',
        '\tfor name in info:',
        '\t\tout += "\\n\\nLicense: %s\\n\\n%s\\n" % [name, info[name]]',
        '\tprint("@@LICENSE@@\\n" + out)', '\tquit()', ''])
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / 'project.godot').write_text('config_version=5\n')
        (Path(tmp) / 'licence.gd').write_text(script)
        run = subprocess.run([godot, '--headless', '--path', tmp, '-s', 'licence.gd'], capture_output=True, text=True)
    text = run.stdout.partition('@@LICENSE@@\n')[2]
    if run.returncode != 0 or 'Godot Engine' not in text:
        sys.exit(f'build_windows: the Godot licence text could not be read (exit {run.returncode}):\n{run.stderr[-2000:]}')
    dest = cache / 'godot-LICENSE.txt'
    if not dest.exists() or dest.read_text() != text:
        dest.write_text(text)
    return dest


# ---- staging ----

def place(src: Path, dest: Path) -> None:
    """Copies src unless dest already holds the same bytes (same size and mtime from an earlier build)."""
    s = src.stat()
    if dest.exists():
        d = dest.stat()
        if d.st_size == s.st_size and d.st_mtime_ns == s.st_mtime_ns:
            return
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dest)


def unzip_to(archive: Path, members: dict[str, str], dest: Path, extract_dir: Path) -> None:
    """members: zip member -> path under dest. Extracted once per archive into the cache, then placed."""
    with zipfile.ZipFile(archive) as z:
        for member, target in members.items():
            cached = extract_dir / member
            if not cached.exists():
                z.extract(member, extract_dir)
            place(cached, dest / target)


def export_exe(godot: str, out: Path) -> None:
    """Exports from a temporary copy of the Godot project whose export preset carries VERSION as the exe's file and
    product version ("0.2.43" -> "0.2.43.0"): the tracked export_presets.cfg is never rewritten by a build."""
    version = (REPO / 'VERSION').read_text().strip() + '.0'
    with tempfile.TemporaryDirectory() as tmp:
        project = Path(tmp) / 'godot'
        shutil.copytree(REPO / 'handheld/godot', project)
        preset = project / 'export_presets.cfg'
        preset.write_text(re.sub(r'(application/(?:file|product)_version=)"[^"]*"', rf'\g<1>"{version}"', preset.read_text()))
        target = Path(tmp) / EXE
        log = Path(tmp) / 'export.log'
        with open(log, 'w') as f:
            code = subprocess.run([godot, '--headless', '--path', str(project), '--export-release', PRESET, str(target)],
                                  stdout=f, stderr=subprocess.STDOUT).returncode
        text = log.read_text(errors='replace')
        if code != 0 or not target.exists() or 'ERROR' in text:
            sys.exit(f'build_windows: export failed (exit {code}):\n{text[-3000:]}')
        if sha256(target) != (sha256(out / EXE) if (out / EXE).exists() else ''):
            shutil.copyfile(target, out / EXE)
    print(f'exported {EXE} {version} ({(out / EXE).stat().st_size // 1_000_000} MB)')


def manifest(out: Path, files: list[str], old: dict) -> dict:
    """Size and SHA-256 per file; a file whose size and mtime match the previous manifest keeps its hash."""
    known = old.get('files', {})
    result = {}
    for rel in files:
        s = (out / rel).stat()
        prev = known.get(rel)
        if prev and prev['size'] == s.st_size and prev.get('mtime_ns') == s.st_mtime_ns:
            result[rel] = prev
        else:
            result[rel] = {'size': s.st_size, 'sha256': sha256(out / rel), 'mtime_ns': s.st_mtime_ns}
    return result


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--out', type=Path, default=DEFAULT_OUT)
    ap.add_argument('--cache', type=Path, default=DEFAULT_CACHE)
    ap.add_argument('--node', default=DEFAULT_NODE, help=f'Node.js version (default {DEFAULT_NODE})')
    ap.add_argument('--python', default=DEFAULT_PYTHON, help='Python embeddable package version')
    ap.add_argument('--godot', default='godot')
    ap.add_argument('--skip-export', action='store_true', help='keep the staged .exe (assembling data only)')
    args = ap.parse_args()
    out, cache = args.out.expanduser(), args.cache.expanduser()
    if out.resolve().is_relative_to(REPO):
        sys.exit('build_windows: the staging folder must be outside the repo')
    # The staging folder is either new/empty or one this tool made (its manifest names this build); anything else is
    # refused, since a rebuild removes files of the previous build from it.
    path = out / 'manifest.json'
    old = {}
    if out.exists() and any(out.iterdir()):
        try:
            old = json.loads(path.read_text())
        except (OSError, ValueError):
            old = {}
        if old.get('name') != NAME:
            sys.exit(f'build_windows: {out} is not empty and holds no manifest of this build; choose an empty folder')
    out.mkdir(parents=True, exist_ok=True)
    cache.mkdir(parents=True, exist_ok=True)
    started = time.time()

    if not args.skip_export or not (out / EXE).exists():
        export_exe(args.godot, out)

    node = node_zip(args.node, cache)
    root = f'node-v{args.node}-win-x64'
    unzip_to(node, {f'{root}/node.exe': 'runtime/node/node.exe', f'{root}/LICENSE': 'runtime/node/LICENSE'}, out,
             cache / f'{root}-extracted')
    py = python_zip(args.python, cache)
    with zipfile.ZipFile(py) as z:
        py_members = {m: f'runtime/python/{m}' for m in z.namelist() if not m.endswith('/')}
    unzip_to(py, py_members, out, cache / f'python-{args.python}-embed-amd64-extracted')

    game = game_files()
    for rel in game:
        place(REPO / rel, out / 'game' / rel)

    # Helper scripts for the Ally (start on the desktop over SSH, screenshot, close): tools\*.ps1; the Hydra library
    # entry tool (tools\ygo-handheld-hydra-entry.ps1, tools\hydra\add-entry.mjs with classic-level for the bundled Node).
    ally = REPO / 'handheld/tools/ally'
    sources = {f'tools/{p.name}': p for p in ally.glob('*.ps1')}
    sources['tools/ygo-handheld-hydra-entry.ps1'] = ally / 'hydra/ygo-handheld-hydra-entry.ps1'
    sources['tools/hydra/add-entry.mjs'] = ally / 'hydra/add-entry.mjs'
    modules, module_versions = hydra_modules(cache)
    sources |= modules
    sources['tools/hydra/package.json'] = HYDRA / 'package.json'
    sources['tools/hydra/package-lock.json'] = HYDRA / 'package-lock.json'
    sources['icon.ico'] = REPO / 'handheld/godot/icon.ico'  # the shortcuts' icon (deploy_ally.py), next to the exe
    # The Hydra library tile's picture, next to the exe like icon.ico.
    sources['ygo-rogue-icon-pixel.png'] = ally / 'ygo-rogue-icon-pixel.png'
    # The bundled fonts' SIL Open Font License texts (licenses\fonts\, listed in manifest.json).
    for lic in sorted((REPO / 'handheld/godot/fonts').glob('*-OFL.txt')):
        sources[f'licenses/fonts/{lic.name}'] = lic
    # The engine inside the exe: Godot's MIT licence and its third-party notices.
    sources['licenses/godot/LICENSE.txt'] = godot_licence(args.godot, cache)
    helpers = sorted(sources)
    for rel in helpers:
        place(sources[rel], out / rel)

    files = sorted([EXE, *py_members.values(), 'runtime/node/node.exe', 'runtime/node/LICENSE', *helpers,
                    *(f'game/{r}' for r in game)])
    # Files of the previous build that are no longer part of it (a module removed from the repo) leave the staging
    # folder; only files that build's manifest lists are ever removed.
    wanted = set(files)
    for rel in sorted(old.get('files', {})):
        stale = out / rel
        if rel not in wanted and stale.is_file() and stale.resolve().is_relative_to(out.resolve()):
            print(f'drop stale {rel}')
            stale.unlink()
    commit = subprocess.run(['git', '-C', str(REPO), 'rev-parse', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
    data = {
        'name': NAME,
        'version': (REPO / 'VERSION').read_text().strip(),
        'commit': commit,
        'built': time.strftime('%Y-%m-%d %H:%M:%S'),
        'exe': EXE,
        'godot': subprocess.run([args.godot, '--version'], capture_output=True, text=True).stdout.strip(),
        'node': args.node,
        'python': args.python,
        'hydra_modules': module_versions,
        'files': manifest(out, files, old),
    }
    path.write_text(json.dumps(data, indent=1))
    total = sum(f['size'] for f in data['files'].values())
    print(f'staged {len(files)} files, {total / 1e6:.0f} MB in {out} ({time.time() - started:.0f} s), commit {commit}')


if __name__ == '__main__':
    main()
