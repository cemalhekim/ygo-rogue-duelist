#!/usr/bin/env node
// Backend host for the Godot handheld client (handheld/godot). The translation layer between the new UI and the
// unchanged game: the duel engine and CPU (android/web/duel.js on ocgcore-wasm) run here in Node, and the campaign
// rules (mobile_backend.dispatch) run in a CPython child (campaign_host.py). The client talks JSON lines over a local
// TCP socket:
//   -> {"id":1,"op":"campaign","action":"init","value":null}     <- {"id":1,"ok":true,"result":{...}}
//   -> {"id":2,"op":"duel","method":"start","args":[...]}        <- {"id":2,"ok":true,"result":{...}}
//   -> {"id":3,"op":"duel.get","path":"pending"}                 <- {"id":3,"ok":true,"result":{...}}
// It prints "READY <port>" once listening, and exits when the client disconnects (the game closed).
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import readline from 'node:readline';
import {spawn} from 'node:child_process';
import {fileURLToPath} from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '../..');
const python = process.env.YGO_PYTHON || (process.platform === 'win32' ? 'python' : 'python3');
const log = (...a) => process.stderr.write(`[host] ${a.join(' ')}\n`);
// ocgcore hands back BigInt codes and flags; the client gets plain numbers.
const toJson = value => JSON.stringify(value, (_k, v) => (typeof v === 'bigint' ? Number(v) : v instanceof Map ? Object.fromEntries(v) : v instanceof Set ? [...v] : v));
const readJson = rel => JSON.parse(fs.readFileSync(path.join(repo, rel), 'utf8').replace(/^﻿/, ''));

// ---- campaign (CPython) ----
const py = spawn(python, ['-u', path.join(here, 'campaign_host.py')], {stdio: ['pipe', 'pipe', 'inherit'], env: process.env});
py.on('exit', code => { log('campaign process exited', code); process.exit(1); });
const waiting = new Map();
let nextPy = 0;
readline.createInterface({input: py.stdout}).on('line', line => {
  const msg = JSON.parse(line), done = waiting.get(msg.id);
  if (!done) return;
  waiting.delete(msg.id);
  msg.ok ? done.resolve(JSON.parse(msg.out)) : done.reject(new Error(msg.error));
});
const campaign = (action, value) => new Promise((resolve, reject) => {
  const id = ++nextPy;
  waiting.set(id, {resolve, reject});
  py.stdin.write(JSON.stringify({id, raw: JSON.stringify({action, value})}) + '\n');
});

// ---- duel engine + CPU (Node, the same modules the web client imports) ----
let duel = null;
async function engine() {
  if (duel) return duel;
  const {MobileDuel} = await import(path.join(repo, 'android/web/duel.js'));
  duel = await new MobileDuel(readJson('data/cards.json')).init([readJson('android/web/engine-data.json'), readJson('android/web/scripts.json')]);
  return duel;
}
const at = (obj, dotted) => dotted.split('.').reduce((o, k) => (o == null ? o : o[k]), obj);

async function handle(msg) {
  switch (msg.op) {
    case 'ping': return 'pong';
    case 'campaign': return campaign(msg.action, msg.value ?? null);
    case 'duel': {
      const d = await engine(), fn = d[msg.method];
      if (typeof fn !== 'function') throw new Error(`no duel method ${msg.method}`);
      return fn.apply(d, msg.args || []);
    }
    case 'duel.get': return at(await engine(), msg.path);
    default: throw new Error(`unknown op ${msg.op}`);
  }
}

// ---- socket ----
const server = net.createServer(socket => {
  log('client connected');
  readline.createInterface({input: socket}).on('line', async line => {
    let msg;
    try { msg = JSON.parse(line); } catch { return; }
    let reply;
    try { reply = {id: msg.id, ok: true, result: await handle(msg)}; }
    catch (e) { log('error', msg.op, e.stack || e); reply = {id: msg.id, ok: false, error: String(e.message || e)}; }
    socket.write(toJson(reply) + '\n');
  });
  socket.on('close', () => { log('client left, shutting down'); py.kill(); process.exit(0); });
});
server.listen(Number(process.env.YGO_PORT || 0), '127.0.0.1', () => {
  process.stdout.write(`READY ${server.address().port}\n`);
});
