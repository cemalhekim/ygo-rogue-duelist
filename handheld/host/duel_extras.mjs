// Host-side helpers for the Godot client's duel (handheld/host/host.mjs): the JSON form of duel answers, and two host
// methods that do what the web client does in its own process (mobile.js) but the Godot client cannot reach on the
// engine object through the method allowlist.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
// The web's content.cards (mobile.js iconChoices(kind, content.cards, …)), read once.
let contentList = null;
const contentCards = () => (contentList ??= JSON.parse(fs.readFileSync(path.join(repo, 'android/web/content.json'), 'utf8').replace(/^\uFEFF/, '')).cards);
// A file URL: Node on Windows refuses a bare C:\ path in import().
const web = rel => import(pathToFileURL(path.join(repo, 'android/web', rel)).href);

// mobile.js encode / decode: a duel answer keeps its BigInt values (ANNOUNCE_RACE races, …) as "123n" strings, so the
// client echoes and saves exactly what the web saves, and the engine gets BigInt back.
export const encode = value => JSON.parse(JSON.stringify(value, (_k, v) => (typeof v === 'bigint' ? v + 'n' : v)));
export const decode = value => JSON.parse(JSON.stringify(value), (_k, v) => (typeof v === 'string' && /^\d+n$/.test(v) ? BigInt(v.slice(0, -1)) : v));

// Engine methods whose result is a duel answer (or a list of answers) the client sends back to respond().
export const ANSWER_METHODS = new Set(['auto', 'choices']);

// random-cards.js prepareEngine: before a duel starts, the engine learns the run's randomized cards (their content
// row, engine data and script), exactly as the web does in startDuel. The cards come from the campaign process itself
// ("random-cards", the same command the web sends), never from the client, and only ids in the randomized range
// (random-cards.js isRandomCard: 191,000,000 to 200,999,999) are installed, so no real card can be replaced.
// Returns the installed ids.
export const isRandomCard = id => Number.isInteger(id) && id >= 191000000 && id < 201000000;
export async function prepareRandom(d, campaign) {
  const reply = await campaign('random-cards', null);
  const list = reply?.result?.cards || [];
  const ids = [];
  for (const {card, script} of list) {
    const id = Number(card?.id);
    if (!isRandomCard(id) || typeof script !== 'string' || !card?.data) continue;
    d.cards.set(id, card);
    d.data[id] = {...card.data, race: BigInt(card.data.race)};
    d.scripts[`c${id}.lua`] = script;
    ids.push(id);
  }
  return ids;
}

// mobile.js summonedStats + activeEffects for the card panel: the stats a monster would have once on the field (relic
// and Field Spell bonuses, smart_policy projectedAttack/projectedDefense), and what changes a monster now (statSources:
// relics and curses with their amounts, equipped cards, other face-up cards whose text changes its stats). Plain data:
// {summoned: {atk, defense, faceUp} | null, sources: [{kind: 'relic'|'curse', key, atk, def} | {kind: 'card', code}]}.
export async function statForecast(d, p, loc, seq, negated) {
  const [{smartContext}, {changesStats}, {L}] = await Promise.all([web('smart_policy.js'), web('active-effects.js'), web('duel.js')]);
  // Client values reach the engine query only when they name a real place.
  if (![0, 1].includes(p)) throw new Error('statForecast: player must be 0 or 1');
  if (![L.DECK, L.HAND, L.MZONE, L.SZONE, L.GRAVE, L.REMOVED, L.EXTRA].includes(loc)) throw new Error('statForecast: unknown location');
  if (!Number.isInteger(seq) || seq < 0 || seq > 255) throw new Error('statForecast: bad sequence');
  if (typeof negated !== 'boolean') throw new Error('statForecast: negated must be a boolean');
  const out = {summoned: null, sources: []};
  const rows = d.query(p, loc) || [];
  const live = rows.find(c => c?.sequence === seq) || rows[seq];
  const base = live?.code ? d.cards.get(Number(live.code)) : null;
  if (!live?.code || !base || !(base.data?.type & 1)) return out;
  const faceDown = loc === L.MZONE && !(live.position & 5);
  if (p === 0 && ([L.HAND, L.GRAVE, L.EXTRA, L.DECK].includes(loc) || faceDown)) {
    try {
      const smart = smartContext(d, 0, L), c = {...live, controller: 0, location: L.HAND, sequence: seq};
      out.summoned = {atk: smart.projectedAttack(c, {equips: false}), defense: smart.projectedDefense(c, {equips: false}), faceUp: faceDown};
    } catch { out.summoned = null; }
  }
  if (![L.MZONE, L.HAND].includes(loc) || (loc === L.HAND && p !== 0)) return out;
  try {
    const smart = smartContext(d, p, L), c = {...live, controller: p, location: loc};
    const {relics, curses} = p === 0 && negated ? {relics: [], curses: []} : smart.statSources(c, p);
    out.sources.push(...relics.map(x => ({kind: 'relic', key: x.key, atk: x.atk || 0, def: x.def || 0})));
    out.sources.push(...curses.filter(x => x.atk || x.def).map(x => ({kind: 'curse', key: x.key, atk: x.atk || 0, def: x.def || 0})));
    if (loc === L.MZONE) {
      const backs = [0, 1].flatMap(s => d.query(s, L.SZONE).filter(Boolean));
      const equips = backs.filter(x => x?.position & 5 && x.equipCard?.controller === p && x.equipCard?.sequence === live.sequence && x.equipCard?.location === L.MZONE);
      for (const x of equips) out.sources.push({kind: 'card', code: x.code});
      const explained = key => out.sources.reduce((sum, x) => sum + (x[key] || 0), 0);
      const unexplained = !equips.length && base.atk >= 0 && base.defense >= 0 && (live.attack - base.atk !== explained('atk') || live.defense - base.defense !== explained('def'));
      if (unexplained) {
        const others = [...backs.filter(x => x.position & 5), ...[0, 1].flatMap(s => d.query(s, L.MZONE).filter(x => x && x.position & 5 && !(s === p && x.sequence === live.sequence)))];
        const seen = new Set();
        for (const x of others) {
          const f = d.cards.get(Number(x.code));
          if (f && !seen.has(x.code) && changesStats(f.desc, base)) { seen.add(x.code); out.sources.push({kind: 'card', code: x.code}); }
        }
      }
    }
  } catch { /* web: the panel shows no rows when the forecast fails */ }
  return out;
}

// ---- the duel loop (mobile.js respond / scheduleAI / playDuelCues / promptMarkup) ----

// web playDuelCues: after each answer the screen animates the engine's presentation cues (MobileDuel.visuals, filled
// by its message handler) and empties that queue as it takes them (engine.visuals.splice(0)). Only the presentation
// queue is touched; plain data (the host turns BigInt codes into numbers).
// The material moves of a Fusion Summon often come out with an earlier answer than the summon itself (the position
// prompt sits between them), so they are kept for ensureFusionCue (the last ten, forgotten at a new turn).
export const takeCues = d => {
  const cues = Array.isArray(d.visuals) ? d.visuals.splice(0) : [];
  if (cues.some(c => c.kind === 'turn')) d.handheldMaterialMoves = [];
  for (const c of cues) if (c.kind === 'move' && (Number(c.reason) & 0x8)) (d.handheldMaterialMoves ??= []).push(c);
  if (d.handheldMaterialMoves?.length > 10) d.handheldMaterialMoves.splice(0, d.handheldMaterialMoves.length - 10);
  return cues;
};

// 'off' is the web's rightClickNoChain (hold B): only a forced window is offered.
const CHAIN_MODES = new Set(['always', 'sometimes', 'never', 'off']);

// web scheduleAI for your own prompts: the answers the web gives without asking you. A chain window the chain mode
// does not offer is passed (after the manual response window when it is the opponent's turn and you hold a card
// that could answer), a forced window with one choice or one mandatory trigger activates it, relic triggers go
// first, Auto-Placement picks the zone and Auto-Pick Single Choices answers a card prompt whose every card must be
// chosen. Returns {response, delay (ms)} or null when the prompt is yours to answer. Arguments are validated: the
// chain mode name, two booleans and a 0-2000 ms window (the player's settings).
export async function playerPlan(d, mode, autoPlacement, autoPickSingle, manualMs) {
  const [{chainWindowAllowed, automaticChainResponse, relicTriggerIndex}, {M, R, L}] = await Promise.all([web('duel-presentation.js'), web('duel.js')]);
  if (!CHAIN_MODES.has(mode)) throw new Error('playerPlan: unknown chain mode');
  if (typeof autoPlacement !== 'boolean' || typeof autoPickSingle !== 'boolean') throw new Error('playerPlan: settings must be booleans');
  if (!Number.isInteger(manualMs) || manualMs < 0 || manualMs > 2000) throw new Error('playerPlan: bad response window');
  const m = d.pending;
  if (!m || m.player !== 0 || d.finished) return null;
  const card = code => d.cards.get(Number(code));
  // mobile.js offerChain: the client passes the held overrides as the mode ('always' while A is held or for the prompt
  // it was released on, 'off' while B is held).
  const offer = !!m.forced || mode !== 'off' && chainWindowAllowed(m, mode, d.activeChain, {turnPlayer: d.player, phase: d.phase,
    attackers: d.query(1 - m.player, L.MZONE)?.filter(c => c && c.position & 1).length, card, script: code => d.scripts?.[`c${code}.lua`]});
  const manualWindow = m.type === M.SELECT_CHAIN && d.player !== 0 && !m.forced && relicTriggerIndex(m) < 0 && !offer
    && m.selects?.some(c => (c.controller ?? c.player) === 0 && [L.HAND, L.MZONE, L.SZONE, L.GRAVE, L.REMOVED].includes(c.location));
  if (manualWindow) return {response: encode({type: R.SELECT_CHAIN, index: null}), delay: manualMs, manual: true};
  const automatic = automaticChainResponse(m, !offer, M, R);
  if (automatic) return {response: encode(automatic), delay: 50};
  // mobile.js autoPlaces / autoPlacement: every offered place is one of your Monster or Spell & Trap Zones.
  if (autoPlacement && m.type === M.SELECT_PLACE) {
    const places = d.choices(m).map(c => c.response.places?.[0]);
    if (places.length > 0 && places.every(p => p && p.player === 0 && [L.MZONE, L.SZONE].includes(p.location))) return {response: encode(d.auto(m)), delay: 50};
  }
  // mobile.js autoSingle.
  if (autoPickSingle && [M.SELECT_CARD, M.SELECT_TRIBUTE].includes(m.type) && !m.can_cancel && m.selects?.length) {
    const all = m.selects.map((_, i) => i), weight = m.type === M.SELECT_TRIBUTE ? m.selects.reduce((n, c) => n + (c.release_param || 1), 0) : all.length;
    if (!(m.min < 1 || all.length > m.max || weight < m.min || all.length !== (m.type === M.SELECT_TRIBUTE ? 1 : m.min)))
      return {response: {type: m.type === M.SELECT_TRIBUTE ? R.SELECT_TRIBUTE : R.SELECT_CARD, indicies: all}, delay: 50};
  }
  if (m.type === M.SELECT_CHAIN && !offer) return {response: encode({type: R.SELECT_CHAIN, index: null}), delay: 50};
  return null;
}

// web promptMarkup's reading of a prompt you answer: its notice (promptNotice), the chain context line
// (prompt-context.js), whether each listed card is known to you (targetKnown), the engine's choices with their labels
// (answers encoded like auto/choices), the card the prompt is about, and the two prompts the web words specially:
// an attack target pick (selection hint 549) and "Attack directly?" (description 31). Read-only.
export async function promptInfo(d) {
  const [{promptContext}, {M, L}, {iconChoices}] = await Promise.all([web('prompt-context.js'), web('duel.js'), web('type-attribute-icons.js')]);
  const m = d.pending;
  if (!m) return null;
  const hint = Number(d.selectionHint);
  const own = d.description(m.description);
  const notice = own || ([M.SELECT_CARD, M.SELECT_UNSELECT_CARD, M.SELECT_TRIBUTE, M.SELECT_SUM].includes(m.type) && Number.isFinite(hint) && hint > 0 ? d.description(hint) || '' : '');
  const known = c => !!c?.code && !!(d.handRevealed?.(0, c) || d.knownFieldCard?.(0, c) || c.controller === 0 || c.location === L.GRAVE || c.location === L.DECK || (c.location !== L.HAND && c.location !== L.DECK && c.location !== L.EXTRA && c.position & 5));
  const cards = m.type === M.SELECT_UNSELECT_CARD ? [...(m.select_cards || []), ...(m.unselect_cards || [])] : (m.selects || m.cards || []);
  const material = [M.SELECT_SUM, M.SELECT_UNSELECT_CARD, M.SELECT_TRIBUTE].includes(m.type);
  // A Type / Attribute declaration offers the web's icon choices (type-attribute-icons.js iconChoices over the list
  // the web passes: content.cards, read from the same file). ANNOUNCE_CARD would list the whole card pool; the
  // keyboard asks announceCards for the names instead.
  const declare = [M.ANNOUNCE_RACE, M.ANNOUNCE_ATTRIB].includes(m.type);
  const icons = declare ? iconChoices(m.type === M.ANNOUNCE_RACE ? 'race' : 'attribute', contentCards(), m.available, m.count).map(x => ({bit: x.bit, name: x.name, icon: x.icon})) : [];
  return {
    notice,
    context: [M.SELECT_CHAIN, M.SELECT_EFFECTYN].includes(m.type) ? promptContext(d, m) : '',
    chainDepth: Number(d.chainDepth) || 0,
    known: cards.map(c => known(c)),
    choices: m.type === M.ANNOUNCE_CARD ? [] : encode(d.choices(m)),
    icons,
    subject: Number(m.code || m.card?.code || (material ? d.materialSubject : 0)) || 0,
    attackTarget: m.type === M.SELECT_CARD && hint === 549 && d.attacker?.player === m.player,
    direct: [M.SELECT_YESNO, M.SELECT_EFFECTYN].includes(m.type) && Number(m.description) === 31,
    // The monster declaring the attack (MobileDuel.attacker, set when the Battle Phase command named it): the aim arrow's start.
    attacker: d.attacker ? {controller: Number(d.attacker.player ?? d.attacker.controller ?? 0), sequence: Number(d.attacker.sequence)} : null,
    timeWizard: d.name(d.effect?.code) === 'Time Wizard',
    // The card whose effect is resolving (MobileDuel.effect), for a question that names no card of its own.
    effect: Number(d.effect?.code) || 0,
    effectPlayer: Number(d.effect?.player) || 0,
    // The card a zone prompt places (MobileDuel.placementCode: the card you summon, set or activate).
    placement: Number(d.placementCode) || 0,
  };
}

// web confirmTargets for a Sum prompt: whether the picked cards make the required total (MobileDuel.sumValid).
export function sumValid(d, indices) {
  if (!Array.isArray(indices) || !indices.every(i => Number.isInteger(i) && i >= 0 && i < 256)) throw new Error('sumValid: bad indices');
  return !!d.pending && d.sumValid(d.pending, indices);
}

// web announce-search over the ANNOUNCE_CARD prompt's choices (engine.choices: the cards whose data matches the
// prompt's opcodes, i.e. only the names the effect lets you declare), filtered by the typed text without regard to
// case as the web filters its buttons. One page at a time: {total, cards: [{code, name}]}. Read-only; the arguments
// are validated (text up to 40 characters, a page of at most 50).
export async function announceCards(d, query, offset, limit) {
  const {M} = await web('duel.js');
  if (typeof query !== 'string' || query.length > 40) throw new Error('announceCards: bad query');
  if (!Number.isInteger(offset) || offset < 0 || offset > 100000) throw new Error('announceCards: bad offset');
  if (!Number.isInteger(limit) || limit < 1 || limit > 50) throw new Error('announceCards: bad limit');
  const m = d.pending;
  if (!m || m.player !== 0 || m.type !== M.ANNOUNCE_CARD) return {total: 0, cards: []};
  const q = query.toLowerCase();
  const all = d.choices(m).filter(c => c.label.toLowerCase().includes(q));
  return {total: all.length, cards: all.slice(offset, offset + limit).map(c => ({code: Number(c.code), name: c.label}))};
}

// mobile.js activationReason ("Why can't I?"): for your Spell or Trap in hand or Set with no Activate on offer, the
// reason its greyed Activate shows (activation-reasons.js activationBlock), '' when no greyed Activate belongs in the
// menu. Read-only: it reads the snapshot, the pending prompt and the content names, and asks the engine nothing.
// Arguments are validated: a location (hand or Spell & Trap Zone) and a sequence.
let contentAll = null;
const content = () => (contentAll ??= JSON.parse(fs.readFileSync(path.join(repo, 'android/web/content.json'), 'utf8').replace(/^﻿/, '')));
export async function activationReason(d, loc, seq) {
  const [{activationBlock, SET_TURN_TEXT}, {M, L}] = await Promise.all([web('activation-reasons.js'), web('duel.js')]);
  if (![L.HAND, L.SZONE].includes(loc)) throw new Error('activationReason: location must be the hand or a Spell & Trap Zone');
  if (!Number.isInteger(seq) || seq < 0 || seq > 255) throw new Error('activationReason: bad sequence');
  if (d.finished || !d.pending) return '';
  const snap = d.snapshot(), me = snap?.players?.[0] || {};
  const live = loc === L.HAND ? me.hand?.[seq] : me.spells?.[seq];
  const code = Number(live?.code);
  if (!code) return '';
  const c = d.cards.get(code), f = loc === L.SZONE ? live : null, names = content();
  const setTurnException = !!(f?.status & 0x10) && [...(me.spells || []), ...(me.monsters || [])].some(x => x && x.position & 5 && SET_TURN_TEXT.test(d.cards.get(Number(x.code))?.desc || ''));
  return activationBlock({setTurnException, type: c?.data?.type, desc: c?.desc, loc, seq, faceDown: !!f && !(f.position & 5), status: f?.status, pending: d.pending, turnPlayer: d.player, phase: d.phase, lp: snap.lp?.[0] ?? d.lp?.[0], spells: me.spells, modifiers: d.aiModifiers, relicName: k => names.artifacts?.[k]?.[0], curseName: k => names.curses?.[k]?.[0], M, L});
}

// mobile.js ensureFusionCue, run after every respond() as the web does: when a Fusion Monster has just reached your
// Monster Zone and the engine's fusion-summon cue names fewer than two materials (or is missing), its materials are
// filled in from the material moves, then the Graveyard / banished difference, then the hand / field difference, and
// the cue is created when missing. Only the presentation queue (d.visuals) changes.
export async function ensureFusionCue(d, before, after) {
  const {L} = await web('duel.js');
  const oldPlayer = before?.players?.[0], newPlayer = after?.players?.[0];
  if (!oldPlayer || !newPlayer || Number(newPlayer.extra) >= Number(oldPlayer.extra)) return;
  const oldMonsters = new Set(oldPlayer.monsters.filter(Boolean).map(c => `${c.sequence}:${c.code}`));
  const summoned = newPlayer.monsters.find(c => c && !oldMonsters.has(`${c.sequence}:${c.code}`) && (Number(d.data?.[c.code]?.type) & 0x40));
  if (!summoned) return;
  const existing = d.visuals.find(c => c.kind === 'fusion-summon' && Number(c.code) === Number(summoned.code));
  const isMonster = code => !!(Number(d.data?.[Number(code)]?.type) & 1);
  const keyOf = c => `${c.controller}:${c.location}:${c.sequence}:${c.code}`;
  let materialCards = (existing?.materialCards || []).filter(c => isMonster(c.code));
  if (materialCards.length < 2) {
    // The web reads only the moves still queued; here the ones taken with the answers just before count too.
    const moved = [...(d.handheldMaterialMoves || []), ...d.visuals].filter(c => c.kind === 'move' && (Number(c.reason) & 0x8) && Number(c.code) > 0 && isMonster(c.code)
      && [L.HAND, L.MZONE, L.GRAVE, L.REMOVED].includes(c.from?.location) && [L.GRAVE, L.REMOVED, L.EXTRA, L.DECK].includes(c.to?.location))
      .map(c => ({code: Number(c.code), controller: c.from.controller, location: c.from.location, sequence: c.from.sequence}));
    // Each move is one card even when two left the same place (the hand closes up, so materials taken one after another
    // all leave from the same slot); a move only stands for an already listed material once.
    // The engine's own entry may name only the code: the first move of that code takes its place.
    const listed = new Map(), bare = new Map();
    for (const c of materialCards) {
      if (c.location == null) bare.set(Number(c.code), (bare.get(Number(c.code)) || 0) + 1);
      else listed.set(keyOf(c), (listed.get(keyOf(c)) || 0) + 1);
    }
    materialCards = materialCards.filter(c => c.location != null);
    for (const c of moved) {
      const k = keyOf(c), n = listed.get(k) || 0, b = bare.get(c.code) || 0;
      if (n) { listed.set(k, n - 1); continue; }
      if (b) bare.set(c.code, b - 1);
      materialCards.push({...c, move: true});
    }
    for (const [code, n] of bare) for (let i = 0; i < n; i++) materialCards.push({code, controller: 0});
  }
  if (materialCards.length < 2) {
    const oldCounts = new Map();
    for (const c of oldPlayer.grave || []) if (c?.code && isMonster(c.code)) oldCounts.set(Number(c.code), (oldCounts.get(Number(c.code)) || 0) + 1);
    for (const c of newPlayer.grave || []) if (c?.code && isMonster(c.code)) {
      const code = Number(c.code), count = oldCounts.get(code) || 0;
      if (count) oldCounts.set(code, count - 1); else materialCards.push({code, controller: 0, location: L.GRAVE, sequence: c.sequence});
    }
    for (const c of newPlayer.banished || []) if (c?.code && isMonster(c.code) && !(oldPlayer.banished || []).some(x => x?.code === c.code)) materialCards.push({code: Number(c.code), controller: 0, location: L.REMOVED, sequence: c.sequence});
  }
  if (materialCards.length < 2) {
    const afterHeld = new Set([...newPlayer.hand, ...newPlayer.monsters].filter(Boolean).map(c => `${c.location}:${c.sequence}:${c.code}`));
    for (const c of oldPlayer.hand.filter(Boolean).concat(oldPlayer.monsters.filter(Boolean))) if (isMonster(c.code) && !afterHeld.has(`${c.location}:${c.sequence}:${c.code}`)) materialCards.push({code: Number(c.code), controller: 0, location: c.location, sequence: c.sequence});
  }
  const unique = new Set();
  materialCards = materialCards.filter(c => { const k = keyOf(c); if (!isMonster(c.code) || (!c.move && unique.has(k))) return false; unique.add(k); return true; }).slice(0, 5).map(({move, ...c}) => c);
  const materials = materialCards.map(c => Number(c.code));
  d.handheldMaterialMoves = [];
  if (existing) { existing.materials = materials; existing.materialCards = materialCards; }
  else d.visuals.push({kind: 'fusion-summon', code: Number(summoned.code), materials, materialCards, card: {controller: 0, location: L.MZONE, sequence: summoned.sequence}});
}
