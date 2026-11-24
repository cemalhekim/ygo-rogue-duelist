"""Handheld (controller-only console) edition of the web build, for the Windows launcher on a ROG Ally.

Builds the normal web edition with tools/build_pwa.py, then turns console mode on for every launch by marking <html>
with class="console" (see android/web/console-mode.js): no mouse, touch or wheel input, no scrollbars, a gliding
selection frame and selection-driven scrolling.

Usage: python tools/build_handheld.py --output <new directory>
"""
from pathlib import Path
import argparse,subprocess,sys

ROOT=Path(__file__).resolve().parents[1]

def main():
 parser=argparse.ArgumentParser();parser.add_argument('--output',type=Path,required=True);parser.add_argument('--skip-sync',action='store_true')
 args=parser.parse_args()
 if not args.skip_sync:subprocess.run([sys.executable,'-B',str(ROOT/'tools/build_android.py'),'--sync-only'],check=True,cwd=ROOT)
 subprocess.run([sys.executable,'-B',str(ROOT/'tools/build_pwa.py'),'--output',str(args.output)],check=True,cwd=ROOT)
 page=args.output/'index.html';text=page.read_text(encoding='utf8')
 old='<html lang="en">';assert text.count(old)==1,'index.html root tag changed'
 page.write_text(text.replace(old,'<html lang="en" class="console">'),encoding='utf8')
 print(f'Handheld build ready: {args.output}')

if __name__=='__main__':main()
