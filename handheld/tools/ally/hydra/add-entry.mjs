// Adds (or corrects) the Hydra Launcher library entry for the handheld build: a custom game "Yu-Gi-Oh! Rogue Duelist
// (Handheld)" that starts C:\Games\YGO Handheld\YGO Handheld.exe and reuses the artwork of the web version's entry
// (%APPDATA%\hydralauncher\Assets\custom-games\ygo-rogue-*.png). Hydra must be closed (ygo-handheld-hydra-entry.ps1
// checks that and keeps a backup). Touches only the two records it owns in the sublevels "games" and "gameShopAssets";
// an existing entry keeps its play time and favourite flag. Prints the records as read back.
//   node add-entry.mjs <hydra-db folder> <exe path> <artwork folder>
import {ClassicLevel} from 'classic-level';

const [dbPath, exe, art] = process.argv.slice(2);
if (!dbPath || !exe || !art) { console.error('usage: node add-entry.mjs <hydra-db> <exe> <artwork folder>'); process.exit(2); }
// A fixed id, so running it again updates the same entry instead of adding a second one.
const objectId = '5d0c7a3e-9b1f-4c62-8e2a-7f1d2c4b6a90';
const key = `custom:${objectId}`;
const title = 'Yu-Gi-Oh! Rogue Duelist (Handheld)';
const img = name => `local:${art}\\ygo-rogue-${name}.png`;

const db = new ClassicLevel(dbPath, {valueEncoding: 'json'});
await db.open();
const games = db.sublevel('games', {valueEncoding: 'json'});
const assets = db.sublevel('gameShopAssets', {valueEncoding: 'json'});
const now = new Date();
const old = await games.get(key).catch(() => undefined);
await games.put(key, {
  title,
  iconUrl: img('icon'), logoImageUrl: img('logo'), libraryHeroImageUrl: img('hero'),
  customIconUrl: img('icon'), customLogoImageUrl: img('logo'), customHeroImageUrl: img('hero'), customCoverImageUrl: img('cover'),
  objectId, shop: 'custom', remoteId: null, isDeleted: false,
  playTimeInMilliseconds: old?.playTimeInMilliseconds ?? 0,
  lastTimePlayed: old?.lastTimePlayed ?? null,
  addedToLibraryAt: old?.addedToLibraryAt ?? now.toISOString(),
  executablePath: exe,
  executablePathUpdatedAt: old?.executablePath === exe ? old.executablePathUpdatedAt : now.toISOString(),
  launchOptions: old?.launchOptions ?? null,
  favorite: old?.favorite ?? false,
  automaticCloudSync: false,
  hasManuallyUpdatedPlaytime: old?.hasManuallyUpdatedPlaytime ?? false,
});
await assets.put(key, {
  updatedAt: now.getTime(), objectId, shop: 'custom', title,
  iconUrl: img('icon'), libraryHeroImageUrl: img('hero'), libraryImageUrl: img('cover'), logoImageUrl: img('logo'),
  logoPosition: null, coverImageUrl: img('cover'), downloadSources: [],
});
console.log(old ? 'updated' : 'added', key);
console.log(JSON.stringify({games: await games.get(key), gameShopAssets: await assets.get(key)}, null, 1));
await db.close();
