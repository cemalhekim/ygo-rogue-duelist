"""Handheld (controller-only console) edition of the web build, for the Windows launcher on a ROG Ally.

Builds the normal web edition with tools/build_pwa.py, then turns console mode on for every launch by marking <html>
with class="console" (see android/web/console-mode.js): no mouse, touch or wheel input, no scrollbars, a gliding
selection frame and selection-driven scrolling.

With --launcher it also lays the build out the way the Windows launcher keeps verified game versions under
%LOCALAPPDATA%\\Shadow Run\\Game (decompiled GameFiles.SelectVerified): <version>.zip, <version>.sha256 and the
extracted <version>\\ folder with the launcher's own web-boot.js and replay hook applied. The launcher plays the
highest verified version, so the handheld build carries its own version (HANDHELD_VERSION) above the official one;
anything that does not match its archive byte for byte is rejected and the bundled official build is reinstalled.

Usage: python tools/build_handheld.py --output <new directory> [--launcher <new directory>] [--skip-sync]
"""
from pathlib import Path
import argparse,hashlib,json,shutil,subprocess,sys,zipfile

ROOT=Path(__file__).resolve().parents[1]
HANDHELD_VERSION='0.2.900'
# GameFiles.AdaptForDesktop in the launcher writes exactly this boot file and replay hook; VerifyInstalled compares them.
LAUNCHER_BOOT="const status = document.querySelector('#loading-status');\nif (status) status.textContent = 'Preparing menu and shop artwork…';\nconst prepareArtwork = async () => {\n  const response = await fetch('startup-assets.json');\n  if (!response.ok) return;\n  const {images} = await response.json();\n  const paths = images.filter(path => /\\/(?:packs|characters|menu)\\//i.test(path)\n    || /shopkeeper|shop[-_]|rogue-duelist-logo/i.test(path)).slice(0, 100);\n  let next = 0;\n  const until = performance.now() + 1800;\n  await Promise.all(Array.from({length: 6}, async () => {\n    while (performance.now() < until && next < paths.length) {\n      const image = new Image();\n      image.src = paths[next++];\n      await image.decode().catch(() => {});\n    }\n  }));\n};\nawait Promise.race([prepareArtwork().catch(console.warn), new Promise(resolve => setTimeout(resolve, 2200))]);\nawait import('./mobile.js');"
REPLAY_ANCHOR='uploaded:old?.steps===copy.responses.length&&old?.ended===copy.ended?old.uploaded:false,ended:copy.ended});'
REPLAY_HOOK=REPLAY_ANCHOR+"void globalThis.ShadowDesktop?.storeReplay(id,stringify(copy)).catch(e=>console.warn('Replay file:',e.message));"

def launcher_layout(build,out):
 out.mkdir(parents=True,exist_ok=False)
 archive=out/f'{HANDHELD_VERSION}.zip'
 with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
  for p in sorted(build.rglob('*')):
   if p.is_file():z.write(p,p.relative_to(build).as_posix())
 digest=hashlib.sha256(archive.read_bytes()).hexdigest().upper()
 (out/f'{HANDHELD_VERSION}.sha256').write_text(digest,encoding='ascii')
 folder=out/HANDHELD_VERSION;shutil.copytree(build,folder)
 (folder/'web-boot.js').write_bytes(LAUNCHER_BOOT.encode('utf8'))
 replays=folder/'replays.js'
 if replays.exists():
  text=replays.read_bytes().decode('utf8');assert REPLAY_ANCHOR in text,'replays.js changed: update REPLAY_ANCHOR'
  replays.write_bytes(text.replace(REPLAY_ANCHOR,REPLAY_HOOK).encode('utf8'))
 print(f'Launcher layout: {out} ({archive.stat().st_size//1_000_000} MB, sha256 {digest[:12]}…)')

def main():
 parser=argparse.ArgumentParser();parser.add_argument('--output',type=Path,required=True);parser.add_argument('--launcher',type=Path);parser.add_argument('--skip-sync',action='store_true')
 args=parser.parse_args()
 if not args.skip_sync:subprocess.run([sys.executable,'-B',str(ROOT/'tools/build_android.py'),'--sync-only'],check=True,cwd=ROOT)
 subprocess.run([sys.executable,'-B',str(ROOT/'tools/build_pwa.py'),'--output',str(args.output)],check=True,cwd=ROOT)
 page=args.output/'index.html';text=page.read_text(encoding='utf8')
 old='<html lang="en">';assert text.count(old)==1,'index.html root tag changed'
 page.write_text(text.replace(old,'<html lang="en" class="console">'),encoding='utf8')
 live=args.output/'live-version.json';data=json.loads(live.read_text(encoding='utf8'));data['version']=HANDHELD_VERSION
 live.write_text(json.dumps(data),encoding='utf8')
 print(f'Handheld build ready: {args.output}')
 if args.launcher:launcher_layout(args.output,args.launcher)

if __name__=='__main__':main()
