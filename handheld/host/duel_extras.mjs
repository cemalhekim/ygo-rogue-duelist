// Host-side helpers for the Godot client's duel (handheld/host/host.mjs): the JSON form of duel answers, and two host
// methods that do what the web client does in its own process (mobile.js) but the Godot client cannot reach on the
// engine object through the method allowlist.
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const web = rel => import(path.join(repo, 'android/web', rel));

// mobile.js encode / decode: a duel answer keeps its BigInt values (ANNOUNCE_RACE races, …) as "123n" strings, so the
// client echoes and saves exactly what the web saves, and the engine gets BigInt back.
export const encode = value => JSON.parse(JSON.stringify(value, (_k, v) => (typeof v === 'bigint' ? v + 'n' : v)));
export const decode = value => JSON.parse(JSON.stringify(value), (_k, v) => (typeof v === 'string' && /^\d+n$/.test(v) ? BigInt(v.slice(0, -1)) : v));

// Engine methods whose result is a duel answer (or a list of answers) the client sends back to respond().
export const ANSWER_METHODS = new Set(['auto', 'choices']);

// random-cards.js prepareEngine: before a duel starts, the engine learns the run's randomized cards (their content
// row, engine data and script), exactly as the web does in startDuel. `list` is the campaign's "random-cards" result
// [{card, script}].
export function prepareRandom(d, list) {
  for (const {card, script} of list || []) {
    d.cards.set(card.id, card);
    d.data[card.id] = {...card.data, race: BigInt(card.data.race)};
    d.scripts[`c${card.id}.lua`] = script;
  }
  return (list || []).length;
}

// mobile.js summonedStats + activeEffects for the card panel: the stats a monster would have once on the field (relic
// and Field Spell bonuses, smart_policy projectedAttack/projectedDefense), and what changes a monster now (statSources:
// relics and curses with their amounts, equipped cards, other face-up cards whose text changes its stats). Plain data:
// {summoned: {atk, defense, faceUp} | null, sources: [{kind: 'relic'|'curse', key, atk, def} | {kind: 'card', code}]}.
export async function statForecast(d, p, loc, seq, negated) {
  const [{smartContext}, {changesStats}, {L}] = await Promise.all([web('smart_policy.js'), web('active-effects.js'), web('duel.js')]);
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
