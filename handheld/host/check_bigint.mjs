#!/usr/bin/env node
// Check: a duel answer holding a BigInt survives the Godot client's round trip unchanged.
//   engine answer (ANNOUNCE_RACE races, BigInt) -> host encode -> JSON line -> client (Godot JSON: numbers become floats,
//   strings stay) -> back to the host -> decode -> the engine gets the same BigInt; and the form the client saves
//   ("response" command) equals the web's saved form (mobile.js encode).
// Run: node handheld/host/check_bigint.mjs   (exit 0 and "ok" when every check passes)
import path from 'node:path';
import assert from 'node:assert/strict';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {encode, decode} from './duel_extras.mjs';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const {DuelEngine, M, R} = await import(pathToFileURL(path.join(repo, 'android/web/engine.js')).href);

// The engine's own answer to a race declaration (engine.js auto: ANNOUNCE_RACE picks races as BigInt).
const prompt = {type: M.ANNOUNCE_RACE, player: 1, count: 1, available: 0x1n | 0x8n | 0x100n};
const engine = Object.create(DuelEngine.prototype);
const answer = DuelEngine.prototype.auto.call(engine, prompt);
assert.equal(answer.type, R.ANNOUNCE_RACE);
assert.ok(answer.races.length > 0 && answer.races.every(v => typeof v === 'bigint'), 'the engine answers with BigInt races');

// Host -> client: the reply line as host.mjs writes it (BigInt left in any other value would become a number).
const line = JSON.stringify(encode(answer), (_k, v) => (typeof v === 'bigint' ? Number(v) : v));
// The client parses it (Godot keeps strings, numbers become floats) and sends it back unchanged.
const client = JSON.parse(line);
const sentBack = JSON.parse(JSON.stringify(client));

// Saved form: what the client puts in the "response" command equals the web's encode(response).
const webSaved = JSON.parse(JSON.stringify(answer, (_k, v) => (typeof v === 'bigint' ? v + 'n' : v)));
assert.deepEqual(sentBack, webSaved, 'the saved answer equals the web save');

// Client -> host -> engine: decode restores the BigInts the engine expects.
const restored = decode(sentBack);
assert.deepEqual(restored, answer, 'respond() gets the original BigInt answer');
assert.ok(restored.races.every(v => typeof v === 'bigint'));

// A web-saved answer replays the same way (resume of a run saved by the web client).
assert.deepEqual(decode(webSaved), answer);
console.log('ok', JSON.stringify(webSaved));
