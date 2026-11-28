#!/usr/bin/env node
// Backend host for the Godot handheld client (handheld/godot). The translation layer between the new UI and the
// unchanged game: the duel engine and CPU (android/web/duel.js on ocgcore-wasm) run here in Node, and the campaign
// rules (mobile_backend.dispatch) run in a CPython child (campaign_host.py). The client talks JSON lines over a local
// TCP socket:
//   -> {"id":1,"op":"campaign","action":"init","value":null}     <- {"id":1,"ok":true,"result":{...}}
//   -> {"id":2,"op":"duel","method":"start","args":[...]}        <- {"id":2,"ok":true,"result":{...}}
//   -> {"id":3,"op":"duel.get","path":"pending"}                 <- {"id":3,"ok":true,"result":{...}}
// It prints "READY <port> <token>" once listening, and exits when the client disconnects (the game closed).
// Only the process that started the host can read that token, and a connection must present it in its first line
// ({"op":"hello","token":...}) before any command runs: other local programs, or a web page probing local ports,
// get nothing.
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import readline from 'node:readline';
import crypto from 'node:crypto';
import {spawn} from 'node:child_process';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {encode, decode, ANSWER_METHODS, prepareRandom, statForecast, takeCues, playerPlan, promptInfo, sumValid, announceCards, activationReason, ensureFusionCue} from './duel_extras.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '../..');
const python = process.env.YGO_PYTHON || (process.platform === 'win32' ? 'python' : 'python3');
const log = (...a) => process.stderr.write(`[host] ${a.join(' ')}\n`);
// ocgcore hands back BigInt codes and flags; the client gets plain numbers (duel answers excepted, see ANSWER_METHODS).
const toJson = value => JSON.stringify(value, (_k, v) => (typeof v === 'bigint' ? Number(v) : v instanceof Map ? Object.fromEntries(v) : v instanceof Set ? [...v] : v));
const readJson = rel => JSON.parse(fs.readFileSync(path.join(repo, rel), 'utf8').replace(/^﻿/, ''));

// ---- campaign (CPython) ----
// UTF-8 mode (-X utf8: the embedded Windows Python runs isolated by its ._pth and ignores PYTHONUTF8): on Windows Python
// would otherwise read and write the pipes and files opened without an encoding as cp1252, and crash on the first
// character outside it (a randomized card's "Ω"). campaign_host.py also sets its streams to UTF-8 itself.
const py = spawn(python, ['-X', 'utf8', '-u', path.join(here, 'campaign_host.py')], {stdio: ['pipe', 'pipe', 'inherit'], env: {...process.env, PYTHONUTF8: '1', PYTHONIOENCODING: 'utf-8'}, windowsHide: true});
let stopping = false;
py.on('exit', code => { log('campaign process exited', code); process.exit(stopping ? 0 : 1); });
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
  const {MobileDuel} = await import(pathToFileURL(path.join(repo, 'android/web/duel.js')).href);
  // The same card list the web builds its engine from (mobile.js startDuel: content.cards plus the tokens), so names,
  // texts and the CPU's reading of them match the web.
  const content = readJson('android/web/content.json');
  duel = await new MobileDuel([...content.cards, ...content.tokenCards]).init([readJson('android/web/engine-data.json'), readJson('android/web/scripts.json')]);
  return duel;
}
// The client may call these engine methods and read plain data paths; nothing else on the object is reachable.
const DUEL_METHODS = new Set(['start', 'respond', 'auto', 'snapshot', 'summary', 'query', 'choices', 'deckCount', 'destroy']);
// Host methods (handled in handle() below) do what the web client does on its own engine object and the allowlist
// cannot reach: teach the engine the run's randomized cards before a start (random-cards.js prepareEngine, cards fetched
// from the campaign here), the card panel's stat forecast (mobile.js summonedStats / activeEffects through the CPU
// module's smartContext), and the duel loop's reads (duel_extras.mjs): takeCues empties the presentation queue the web
// animates (engine.visuals.splice(0)), playerPlan is scheduleAI's automatic answer for your prompt, promptInfo the
// prompt's texts and labelled choices (and the Type / Attribute icon choices), sumValid a Sum prompt's check,
// announceCards a page of the names a card-name declaration may take, activationReason the greyed Activate's reason,
// setSignatures the duelists' signature monsters (engine.signatureCards). Arguments are validated; all return plain data
// and none can change cards or scripts. The engine's own `start` does take a script: the duel's passives Lua, which the
// client passes on from the campaign's mobile_duel setup (as the web does), so only the trusted client can send it.
const BLOCKED_KEYS = new Set(['__proto__', 'constructor', 'prototype']);
const at = (obj, dotted) => String(dotted).split('.').reduce((o, k) => {
  if (BLOCKED_KEYS.has(k)) throw new Error('path not allowed');
  const v = o == null ? o : o[k];
  if (typeof v === 'function') throw new Error('path not allowed');
  return v;
}, obj);

// The campaign actions the client sends (Game.command / Backend.campaign in handheld/godot/scripts); anything else is
// refused. Debug codes (cheat) only in a scripted probe run (YGO_PROBE in the environment the game started the host in).
const CAMPAIGN_ACTIONS = new Set(['init', 'select-slot', 'new', 'settings', 'notices', 'random-cards', 'pack-inspect', 'toggle',
  'deselect-all', 'mark', 'golden-card', 'sleeve-mark', 'choose', 'begin', 'response', 'duel-checkpoint', 'finish',
  'peek-deck', 'reveal-opponent', 'boss-reroll', 'reward-reroll', 'reward-accept', 'free-packs-seen', 'buy-many',
  'shop-reroll', 'relic-lock', 'sell-relic', 'relic-pick', 'relic-pick-reroll', 'card-pick', 'name-change',
  'weight-pick', 'choose-monster-type', 'cursed-choose', 'cursed-reroll', 'cursed-skip', 'champion', 'next-loop',
  'secret-relicless', 'restart-run', ...(process.env.YGO_PROBE ? ['cheat'] : [])]);

async function handle(msg) {
  switch (msg.op) {
    case 'ping': return 'pong';
    case 'campaign':
      if (!CAMPAIGN_ACTIONS.has(msg.action)) throw new Error(`campaign action not allowed: ${msg.action}`);
      return campaign(msg.action, msg.value ?? null);
    case 'duel': {
      const d = await engine();
      // Host methods take plain arguments (no BigInt reviver); prepareRandom takes none from the client at all.
      if (msg.method === 'prepareRandom') return prepareRandom(d, campaign);
      if (msg.method === 'statForecast') return statForecast(d, ...(msg.args || []));
      if (msg.method === 'takeCues') return takeCues(d);
      if (msg.method === 'playerPlan') return playerPlan(d, ...(msg.args || []));
      if (msg.method === 'promptInfo') return promptInfo(d);
      if (msg.method === 'sumValid') return sumValid(d, ...(msg.args || []));
      if (msg.method === 'announceCards') return announceCards(d, ...(msg.args || []));
      if (msg.method === 'activationReason') return activationReason(d, ...(msg.args || []));
      // mobile.js startDuel: engine.signatureCards = duelSignatureMonsters() (the duelists' signature monsters, whose
      // summons get the signature-summon cue). Presentation only; whole card ids.
      if (msg.method === 'setSignatures') {
        const ids = msg.args?.[0];
        if (!Array.isArray(ids) || ids.length > 64 || !ids.every(Number.isInteger)) throw new Error('setSignatures: ids must be whole numbers');
        d.signatureCards = new Set(ids);
        return ids.length;
      }
      const args = decode(msg.args || []);
      if (!DUEL_METHODS.has(msg.method)) throw new Error(`duel method not allowed: ${msg.method}`);
      const fn = d[msg.method];
      if (typeof fn !== 'function') throw new Error(`no duel method ${msg.method}`);
      // web respond(): your answer is followed by ensureFusionCue on the snapshots before and after it.
      const yours = msg.method === 'respond' && d.pending?.player === 0;
      const before = yours ? d.snapshot() : null;
      const result = fn.apply(d, args);
      if (yours) await ensureFusionCue(d, before, result && result.players ? result : d.snapshot());
      // An answer goes back to respond() and into the save as it is: its BigInts stay "123n" (mobile.js encode).
      return ANSWER_METHODS.has(msg.method) ? encode(result) : result;
    }
    case 'duel.get': return at(await engine(), msg.path);
    // web startDuel's retry: the duel object is dropped and the next call builds a fresh MobileDuel.
    case 'duel.reset': {
      if (duel) { try { duel.destroy(); } catch (e) { log('destroy before reset failed', e.message); } }
      duel = null;
      return true;
    }
    default: throw new Error(`unknown op ${msg.op}`);
  }
}

// ---- lifetime ----
// The game holds the host's stdin open for its whole life. When that pipe closes (the game died, even before it
// connected), the client leaves or no trusted client arrives within 30 s, the host stops and takes the campaign process
// with it, so a crashed game never leaves node/python behind. The campaign process is never cut off mid-command (a
// half-written save): its stdin is closed, it finishes the commands already sent and exits on its own; only one that
// lingers past 3 s is killed.
const stop = why => {
  if (stopping) return;
  stopping = true;
  log(why);
  py.stdin.end();
  setTimeout(() => { log('campaign process did not exit within 3 s, killing it'); py.kill(); process.exit(0); }, 3000);
};
process.stdin.on('end', () => stop('the game closed its pipe, shutting down'));
process.stdin.on('close', () => stop('the game closed its pipe, shutting down'));
process.stdin.resume();
const noClient = setTimeout(() => stop('no client within 30 s, shutting down'), 30000);

// ---- socket ----
const token = crypto.randomBytes(24).toString('hex');
const sameToken = given => typeof given === 'string' && given.length === token.length && crypto.timingSafeEqual(Buffer.from(given), Buffer.from(token));
// A connection that has not presented the token gets 5 s and lines of at most 1 MB.
const MAX_UNTRUSTED_LINE = 1 << 20;
const server = net.createServer(socket => {
  let trusted = false, partial = 0;
  socket.setTimeout(5000, () => { if (!trusted) { log('dropped a connection that sent no token'); socket.destroy(); } });
  socket.on('data', chunk => {
    if (trusted) return;
    const nl = chunk.lastIndexOf(10);
    partial = nl < 0 ? partial + chunk.length : chunk.length - nl - 1;
    if (partial > MAX_UNTRUSTED_LINE) { log('dropped a connection with an over-long line'); socket.destroy(); }
  });
  readline.createInterface({input: socket}).on('line', async line => {
    let msg;
    try { msg = JSON.parse(line); } catch { if (!trusted) socket.destroy(); return; }
    if (!msg || typeof msg !== 'object') { if (!trusted) socket.destroy(); return; }
    if (!trusted) {
      if (msg.op !== 'hello' || !sameToken(msg.token)) { log('rejected a connection without the token'); socket.destroy(); return; }
      trusted = true;
      socket.setTimeout(0);
      clearTimeout(noClient);
      log('client connected');
      socket.write(toJson({id: msg.id, ok: true, result: 'hello'}) + '\n');
      return;
    }
    let reply;
    try { reply = {id: msg.id, ok: true, result: await handle(msg)}; }
    catch (e) { log('error', msg.op, e.stack || e); reply = {id: msg.id, ok: false, error: String(e.message || e)}; }
    // A reply to a client that has left (its command still ran, the host is stopping) goes nowhere.
    if (!socket.destroyed) socket.write(toJson(reply) + '\n');
  });
  socket.on('error', e => log('socket error', e.message));
  socket.on('close', () => { if (trusted) stop('client left, shutting down'); });
});
// A stopped host never leaves its campaign process behind.
for (const sig of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(sig, () => { py.kill(); process.exit(0); });
server.listen(Number(process.env.YGO_PORT || 0), '127.0.0.1', () => {
  process.stdout.write(`READY ${server.address().port} ${token}\n`);
});
