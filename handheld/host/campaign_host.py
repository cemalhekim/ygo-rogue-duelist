"""Campaign side of the handheld backend host (handheld/host/host.mjs).

Runs the shared campaign rules in CPython exactly as the web client runs them in Pyodide: every request is the same
JSON the web client passes to mobile_backend.dispatch(), and the reply is that function's JSON, one line each way.
Saves live in YGO_SAVES (default: <repo>/saves) instead of the browser's storage.
"""
import json,os,sys
# The pipes to host.mjs are UTF-8 JSON lines whatever the system code page (Windows: cp1252) and line ending.
sys.stdin.reconfigure(encoding='utf-8')
sys.stdout.reconfigure(encoding='utf-8',newline='\n')
sys.stderr.reconfigure(encoding='utf-8',errors='backslashreplace')
from pathlib import Path

REPO=Path(__file__).resolve().parents[2]
sys.path[:0]=[str(REPO),str(REPO/'android')]
os.chdir(REPO)
(REPO/'runtime/puzzles').mkdir(parents=True,exist_ok=True)  # the campaign writes each duel's puzzle there; a packaged game folder starts without it
import storage
if os.environ.get('YGO_SAVES'):
 storage.ROOT=Path(os.environ['YGO_SAVES']);storage.ROOT.mkdir(parents=True,exist_ok=True)
import mobile_backend

out=sys.stdout;sys.stdout=sys.stderr  # campaign prints go to the log, never into the reply stream
for line in sys.stdin:
 if not line.strip():continue
 msg=json.loads(line)
 try:reply={'id':msg['id'],'ok':True,'out':mobile_backend.dispatch(msg['raw'])}
 except Exception as e:
  import traceback;traceback.print_exc()
  reply={'id':msg['id'],'ok':False,'error':f'{type(e).__name__}: {e}'}
 out.write(json.dumps(reply,ensure_ascii=False)+'\n');out.flush()
