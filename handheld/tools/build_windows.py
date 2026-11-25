"""Windows build of the handheld client for the ROG Ally, assembled in a staging folder outside the repo.

    python3 handheld/tools/build_windows.py [--out DIR] [--cache DIR] [--node 26.8.2] [--python 3.14.10] [--skip-export]

Layout of the staging folder (deployed as it is to C:\\Games\\YGO Handheld by deploy_ally.py):

    YGO Handheld.exe        Godot release export, the .pck embedded (export preset "Windows Desktop")
    game\\                   what the host, the campaign and the client read at runtime (a pruned copy of the repo)
    runtime\\node\\node.exe   official Node.js Windows x64 build (backend.gd starts handheld\\host\\host.mjs with it)
    runtime\\python\\         official Python embeddable package (backend.gd hands it to the host as YGO_PYTHON)
    tools\\                 PowerShell helpers for the Ally (handheld/tools/ally: desktop start over SSH, screenshot, close)
                            and the Hydra Launcher entry tool (tools\\hydra, classic-level from npm)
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
DEFAULT_PYTHON = '3.14.10'
CLASSIC_LEVEL = '3.0.0'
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
    for sub in ('vendor', 'sound', 'textures', 'assets'):
        files += tree(f'android/web/{sub}')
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


def hydra_modules(cache: Path) -> dict[str, Path]:
    """classic-level (Hydra's LevelDB binding) and its dependencies from npm, with only the win32-x64 prebuilt binary."""
    prefix = cache / f'hydra-classic-level-{CLASSIC_LEVEL}'
    if not (prefix / 'node_modules/classic-level/package.json').exists():
        subprocess.run(['npm', 'install', '--prefix', str(prefix), '--ignore-scripts', '--no-audit', '--no-fund',
                        '--no-save', f'classic-level@{CLASSIC_LEVEL}'], check=True)
    modules = prefix / 'node_modules'
    result = {}
    for p in sorted(modules.rglob('*')):
        rel = p.relative_to(modules).as_posix()
        source = rel.startswith('classic-level/deps/') or rel.endswith(('.cc', '.h', '.gyp'))  # the C++ source of the binding
        if p.is_file() and not source and ('/prebuilds/' not in f'/{rel}' or '/prebuilds/win32-x64/' in f'/{rel}'):
            result[f'tools/hydra/node_modules/{rel}'] = p
    return result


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
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp) / EXE
        log = Path(tmp) / 'export.log'
        with open(log, 'w') as f:
            code = subprocess.run([godot, '--headless', '--path', str(REPO / 'handheld/godot'), '--export-release', PRESET,
                                   str(target)], stdout=f, stderr=subprocess.STDOUT).returncode
        text = log.read_text(errors='replace')
        if code != 0 or not target.exists() or 'ERROR' in text:
            sys.exit(f'build_windows: export failed (exit {code}):\n{text[-3000:]}')
        if sha256(target) != (sha256(out / EXE) if (out / EXE).exists() else ''):
            shutil.copyfile(target, out / EXE)
    print(f'exported {EXE} ({(out / EXE).stat().st_size // 1_000_000} MB)')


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
    ap.add_argument('--node', default=subprocess.run(['node', '--version'], capture_output=True, text=True).stdout.strip().lstrip('v'),
                    help='Node.js version (default: the version of node on this machine)')
    ap.add_argument('--python', default=DEFAULT_PYTHON, help='Python embeddable package version')
    ap.add_argument('--godot', default='godot')
    ap.add_argument('--skip-export', action='store_true', help='keep the staged .exe (assembling data only)')
    args = ap.parse_args()
    out, cache = args.out.expanduser(), args.cache.expanduser()
    if out.resolve().is_relative_to(REPO):
        sys.exit('build_windows: the staging folder must be outside the repo')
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
    sources |= hydra_modules(cache)
    helpers = sorted(sources)
    for rel in helpers:
        place(sources[rel], out / rel)

    files = sorted([EXE, *py_members.values(), 'runtime/node/node.exe', 'runtime/node/LICENSE', *helpers,
                    *(f'game/{r}' for r in game)])
    # Files of an earlier build that are no longer part of it (a module removed from the repo) leave the staging folder.
    wanted = set(files) | {'manifest.json'}
    for p in sorted(out.rglob('*')):
        if p.is_file() and p.relative_to(out).as_posix() not in wanted:
            print(f'drop stale {p.relative_to(out).as_posix()}')
            p.unlink()

    path = out / 'manifest.json'
    old = json.loads(path.read_text()) if path.exists() else {}
    commit = subprocess.run(['git', '-C', str(REPO), 'rev-parse', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
    data = {
        'name': 'YGO Rogue Duelist Handheld',
        'version': (REPO / 'VERSION').read_text().strip(),
        'commit': commit,
        'built': time.strftime('%Y-%m-%d %H:%M:%S'),
        'exe': EXE,
        'godot': subprocess.run([args.godot, '--version'], capture_output=True, text=True).stdout.strip(),
        'node': args.node,
        'python': args.python,
        'files': manifest(out, files, old),
    }
    path.write_text(json.dumps(data, indent=1))
    total = sum(f['size'] for f in data['files'].values())
    print(f'staged {len(files)} files, {total / 1e6:.0f} MB in {out} ({time.time() - started:.0f} s), commit {commit}')


if __name__ == '__main__':
    main()
