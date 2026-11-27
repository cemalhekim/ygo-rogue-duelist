"""Installs or updates the Windows build (staged by build_windows.py) on the ROG Ally over SSH.

    python3 handheld/tools/deploy_ally.py [--staging DIR] [--host user@ally] [--verify] [--dry-run]

Sends only what is new or changed: the Ally's file sizes are compared with the build manifest, and a file is taken as
current when the manifest the Ally kept from the last deploy has the same SHA-256 for it. The first deploy (no manifest
on the Ally yet) and --verify hash every file on the Ally instead, so files copied there by other means are not sent
again. The changed files travel as one tar.gz (scp), are unpacked into C:\\Games\\YGO Handheld, checked against their
SHA-256 there, and only then the Ally's manifest is replaced. Files of the previous deploy that the new build no longer
has are removed; nothing else on the Ally is deleted. Saves live in %APPDATA%\\Godot\\app_userdata\\YGO Rogue Duelist
Handheld (Godot's user data folder), which a deploy never touches. The deploy refuses to run while the game, or a node/python it started from runtime\\, runs.
It also keeps a Start menu and a Desktop shortcut "YGO Rogue Duelist" to the game (and removes the old "... (Handheld)" ones). Safe to run again at any time.
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import subprocess
import sys
import tarfile
import tempfile
import time
from pathlib import Path

DEFAULT_STAGING = Path.home() / 'Workspace/Personal/_build/ygo-handheld-win'
DEFAULT_HOST = os.environ.get('YGO_ALLY_HOST', '')  # user@host of the device
ROOT = r'C:\Games\YGO Handheld'
SHORTCUT = 'YGO Rogue Duelist'
OLD_SHORTCUT = 'YGO Rogue Duelist (Handheld)'  # created by earlier deploys; removed now
# The game, or a host/campaign process it started (runtime\\node, runtime\\python), still running from the install folder.
RUNNING = f"""
(Get-CimInstance Win32_Process | Where-Object {{ $_.ExecutablePath -like '{ROOT}\\*' -and $_.Name -in @('YGO Handheld.exe','node.exe','python.exe','pythonw.exe') }} | ForEach-Object {{ "$($_.Name) $($_.ProcessId)" }}) -join ', '
"""


def ps(host: str, script: str, check: bool = True) -> str:
    """Runs a PowerShell script on the Ally and returns its standard output."""
    script = "$ProgressPreference='SilentlyContinue';$ErrorActionPreference='Stop';" \
             "[Console]::OutputEncoding=[Text.Encoding]::UTF8;\n" + script
    enc = base64.b64encode(script.encode('utf-16-le')).decode()
    r = subprocess.run(['ssh', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=20', host,
                        f'powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand {enc}'], capture_output=True)
    out = r.stdout.decode('utf-8', 'replace')
    if check and r.returncode != 0:
        err = r.stderr.decode('utf-8', 'replace')
        sys.exit(f'deploy_ally: remote step failed (exit {r.returncode}):\n{out[-2000:]}\n{_clean(err)[-3000:]}')
    return out


def _clean(err: str) -> str:
    """PowerShell's stderr is CLIXML; keep its error lines readable."""
    if '#< CLIXML' not in err:
        return err
    import re
    return '\n'.join(re.sub(r'_x000D__x000A_', '', m) for m in re.findall(r'<S S="Error">(.*?)</S>', err))


def remote_files(host: str, hashed: bool) -> tuple[dict, dict]:
    """(files, manifest): the Ally's files under the install folder {rel: (size, sha256 or '')} and its last manifest."""
    script = f"""
$root='{ROOT}'
$n=$root.Length+1
$sha=[Security.Cryptography.SHA256]::Create()
$sb=New-Object Text.StringBuilder
if(Test-Path -LiteralPath $root){{
 Get-ChildItem -LiteralPath $root -Recurse -File -Force | ForEach-Object {{
  $rel=$_.FullName.Substring($n).Replace('\\','/')
  $h=''
  if(${'true' if hashed else 'false'} -and ($rel -like 'game/*' -or $rel -like 'runtime/*' -or $rel -like 'tools/*' -or $rel -like '*.exe') -and $rel -notlike '*/__pycache__/*' -and $rel -notlike 'game/runtime/*'){{
   $s=[IO.File]::OpenRead($_.FullName);try{{$h=[BitConverter]::ToString($sha.ComputeHash($s)).Replace('-','').ToLower()}}finally{{$s.Dispose()}}
  }}
  [void]$sb.Append("$($_.Length)`t$h`t$rel`n")
 }}
}}
[Console]::Out.Write($sb.ToString())
"""
    files = {}
    for line in ps(host, script).splitlines():
        if line.count('\t') >= 2:
            size, digest, rel = line.split('\t', 2)
            files[rel] = (int(size), digest)
    manifest = {}
    if 'manifest.json' in files:
        try:
            manifest = json.loads(ps(host, f"[Console]::Out.Write([IO.File]::ReadAllText('{ROOT}\\manifest.json'))"))
            if not isinstance(manifest.get('files'), dict):
                raise ValueError('no file list')
        except ValueError as e:
            # A damaged manifest on the Ally is not trusted: the deploy hashes every file instead.
            print(f'the manifest on the Ally is unreadable ({e}); hashing the files there instead')
            manifest = {}
    return files, manifest


def plan(local: dict, remote: dict, old: dict) -> tuple[list[str], list[str]]:
    """(send, prune): files to send, and files of the last deploy that this build no longer has."""
    known = old.get('files', {})
    send = []
    for rel, f in local['files'].items():
        size, digest = remote.get(rel, (None, ''))
        if size != f['size']:
            send.append(rel)
        elif digest:
            if digest != f['sha256']:
                send.append(rel)
        elif known.get(rel, {}).get('sha256') != f['sha256']:
            send.append(rel)
    prune = sorted(rel for rel in known if rel not in local['files'] and rel in remote)
    return sorted(send), prune


def apply_script() -> str:
    return f"""
$root='{ROOT}'
$d="$root\\.deploy"
$busy=Get-CimInstance Win32_Process | Where-Object {{ $_.ExecutablePath -like "$root\\*" -and $_.Name -in @('YGO Handheld.exe','node.exe','python.exe','pythonw.exe') }}
if($busy){{ throw 'The game (or its node/python) is running on the Ally: close it and deploy again.' }}
& "$env:SystemRoot\\System32\\tar.exe" -xzf "$d\\upload.tar.gz" -C "$root"
if($LASTEXITCODE -ne 0){{ throw "tar failed with exit code $LASTEXITCODE" }}
$sha=[Security.Cryptography.SHA256]::Create()
$bad=@()
foreach($line in [IO.File]::ReadAllLines("$root\\.deploy-check.txt")){{
 $h,$rel=$line.Split("`t",2)
 $p=Join-Path $root $rel
 $s=[IO.File]::OpenRead($p);try{{$got=[BitConverter]::ToString($sha.ComputeHash($s)).Replace('-','').ToLower()}}finally{{$s.Dispose()}}
 if($got -ne $h){{ $bad+=$rel }}
}}
if($bad.Count){{ throw ("hash mismatch after unpacking: " + ($bad -join ', ')) }}
foreach($rel in [IO.File]::ReadAllLines("$root\\.deploy-prune.txt")){{
 if(-not $rel){{ continue }}
 if(-not ($rel -like 'game/*' -or $rel -like 'runtime/*' -or $rel -like 'tools/*' -or $rel -like '*.exe') -or $rel -like '*..*'){{ continue }}
 $p=Join-Path $root $rel
 if(Test-Path -LiteralPath $p){{ Remove-Item -LiteralPath $p -Force; "removed $rel" }}
}}
Move-Item -LiteralPath "$root\\.deploy-manifest.json" -Destination "$root\\manifest.json" -Force
Remove-Item -LiteralPath "$d\\upload.tar.gz","$root\\.deploy-check.txt","$root\\.deploy-prune.txt" -Force
Remove-Item -LiteralPath $d -Force
"installed $((Get-Content -Raw "$root\\manifest.json" | ConvertFrom-Json).files.PSObject.Properties.Name.Count) files"
"""


def shortcut_script(exe: str) -> str:
    """Start menu and Desktop shortcuts to the game (created or corrected, never duplicated), and the Hydra entry script
    at C:\\Tools\\ygo-handheld-hydra-entry.ps1 (it runs the tool in the game folder's tools\\hydra)."""
    return f"""
$hydra='{ROOT}\\tools\\ygo-handheld-hydra-entry.ps1'
if(Test-Path -LiteralPath $hydra){{
 New-Item -ItemType Directory -Force -Path 'C:\\Tools' | Out-Null
 Copy-Item -LiteralPath $hydra -Destination 'C:\\Tools\\ygo-handheld-hydra-entry.ps1' -Force
 'hydra entry script: C:\\Tools\\ygo-handheld-hydra-entry.ps1'
}}
$target='{ROOT}\\{exe}'
$icon=if(Test-Path -LiteralPath '{ROOT}\\icon.ico'){{'{ROOT}\\icon.ico'}}else{{"$target,0"}}
$shell=New-Object -ComObject WScript.Shell
foreach($dir in @([Environment]::GetFolderPath('Programs'),[Environment]::GetFolderPath('Desktop'))){{
 $old=Join-Path $dir '{OLD_SHORTCUT}.lnk'
 if(Test-Path -LiteralPath $old){{ Remove-Item -LiteralPath $old -Force; "old shortcut removed: $old" }}
 $lnk=Join-Path $dir '{SHORTCUT}.lnk'
 $s=$shell.CreateShortcut($lnk)
 if($s.TargetPath -ne $target -or $s.WorkingDirectory -ne '{ROOT}' -or $s.IconLocation -ne $icon){{
  $s.TargetPath=$target;$s.WorkingDirectory='{ROOT}';$s.IconLocation=$icon;$s.Description='Yu-Gi-Oh! Rogue Duelist, handheld client';$s.Save()
  "shortcut written: $lnk"
 }} else {{ "shortcut ok: $lnk" }}
}}
"""


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--staging', type=Path, default=DEFAULT_STAGING)
    ap.add_argument('--host', default=DEFAULT_HOST, required=not DEFAULT_HOST,
                    help='SSH target, user@host (default: $YGO_ALLY_HOST)')
    ap.add_argument('--verify', action='store_true', help='hash every file on the Ally instead of trusting its manifest')
    ap.add_argument('--dry-run', action='store_true', help='only print what would be sent')
    args = ap.parse_args()
    staging = args.staging.expanduser()
    local = json.loads((staging / 'manifest.json').read_text())
    started = time.time()

    busy = ps(args.host, RUNNING).strip()
    if busy:
        sys.exit(f'deploy_ally: the game is running on the Ally ({busy}); close it and deploy again. Nothing was changed.')
    probe, old = remote_files(args.host, hashed=False)
    if args.verify or not old:
        print('hashing the files on the Ally (first deploy or --verify) …')
        probe, old = remote_files(args.host, hashed=True)
    send, prune = plan(local, probe, old)
    size = sum(local['files'][r]['size'] for r in send)
    for rel in send:
        print(f'send  {rel}  ({local["files"][rel]["size"]:,} B)')
    for rel in prune:
        print(f'prune {rel}')
    print(f'{len(send)} of {len(local["files"])} files to send ({size / 1e6:.1f} MB), {len(prune)} to remove '
          f'(build {local["version"]} {local["commit"]}, {local["built"]})')
    if args.dry_run:
        return

    # Even with no file to send, a new build's manifest (commit, build time) replaces the Ally's.
    if send or prune or old.get('built') != local['built'] or old.get('commit') != local['commit']:
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / 'upload.tar.gz'
            check = Path(tmp) / 'check.txt'
            check.write_text(''.join(f'{local["files"][r]["sha256"]}\t{r}\n' for r in send))
            pruned = Path(tmp) / 'prune.txt'
            pruned.write_text(''.join(f'{r}\n' for r in prune))
            remote_manifest = Path(tmp) / 'manifest.json'
            remote_manifest.write_text(json.dumps({k: v for k, v in local.items() if k != 'files'} | {
                'files': {r: {'size': f['size'], 'sha256': f['sha256']} for r, f in local['files'].items()}}, indent=1))
            with tarfile.open(archive, 'w:gz', compresslevel=1, format=tarfile.PAX_FORMAT) as tar:
                for rel in send:
                    tar.add(staging / rel, arcname=rel, recursive=False)
                tar.add(check, arcname='.deploy-check.txt')
                tar.add(pruned, arcname='.deploy-prune.txt')
                tar.add(remote_manifest, arcname='.deploy-manifest.json')
            print(f'upload {archive.stat().st_size / 1e6:.1f} MB …')
            ps(args.host, f"New-Item -ItemType Directory -Force -Path '{ROOT}\\.deploy' | Out-Null")
            target = f'{args.host}:' + (ROOT + '\\.deploy\\upload.tar.gz').replace('\\', '/')
            subprocess.run(['scp', '-q', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=20', str(archive), target], check=True)
        print(ps(args.host, apply_script()).strip())
    print(ps(args.host, shortcut_script(local['exe'])).strip())
    print(f'deploy done in {time.time() - started:.0f} s')


if __name__ == '__main__':
    main()
