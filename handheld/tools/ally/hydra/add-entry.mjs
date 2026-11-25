// Hydra Launcher library entry for the handheld build: a custom game "Yu-Gi-Oh! Rogue Duelist" that starts
// C:\Games\YGO Handheld\YGO Handheld.exe with the artwork of the web version's entry
// (%APPDATA%\hydralauncher\Assets\custom-games\ygo-rogue-*.png). Hydra must be closed (ygo-handheld-hydra-entry.ps1
// checks that and keeps a backup). Reads and writes only records it is given by key in the sublevels "games" and
// "gameShopAssets"; nothing else in the database is opened, listed or printed.
//   node add-entry.mjs add <hydra-db> <exe path> <artwork folder> [icon png] add or correct the entry (play time is kept)
//   node add-entry.mjs remove <hydra-db>                             remove the entry (both records)
//   node add-entry.mjs removekey <hydra-db> custom:<uuid>            remove another custom entry (exact key; games,
//                                                                    gameShopAssets and downloads only; no files)
//   node add-entry.mjs show <hydra-db> [key …]                       print these records (default: this entry's)
import {ClassicLevel} from 'classic-level';

// A fixed id, so running it again updates the same entry instead of adding a second one.
export const OBJECT_ID = '5d0c7a3e-9b1f-4c62-8e2a-7f1d2c4b6a90';
const KEY = `custom:${OBJECT_ID}`;
const TITLE = 'Yu-Gi-Oh! Rogue Duelist';

const [command, dbPath, ...rest] = process.argv.slice(2);
if (!['add', 'remove', 'removekey', 'show'].includes(command) || !dbPath || (command === 'add' && rest.length < 2)) {
  console.error('usage: node add-entry.mjs add <hydra-db> <exe> <artwork folder> | remove <hydra-db> | removekey <hydra-db> custom:<uuid> | show <hydra-db> [key …]');
  process.exit(2);
}

const db = new ClassicLevel(dbPath, {valueEncoding: 'json'});
await db.open();
const games = db.sublevel('games', {valueEncoding: 'json'});
const assets = db.sublevel('gameShopAssets', {valueEncoding: 'json'});
const read = async key => ({key, games: await games.get(key) ?? null, gameShopAssets: await assets.get(key) ?? null});

if (command === 'add') {
  const [exe, art, iconPng] = rest;  // iconPng: file name inside the artwork folder for the icon fields
  const img = name => `local:${art}\\ygo-rogue-${name}.png`;
  const icon = iconPng ? `local:${art}\\${iconPng}` : img('icon');
  const now = new Date();
  const old = await games.get(KEY);
  await games.put(KEY, {
    title: TITLE,
    iconUrl: icon, logoImageUrl: img('logo'), libraryHeroImageUrl: img('hero'),
    customIconUrl: icon, customLogoImageUrl: img('logo'), customHeroImageUrl: img('hero'), customCoverImageUrl: img('cover'),
    objectId: OBJECT_ID, shop: 'custom', remoteId: null, isDeleted: false,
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
  await assets.put(KEY, {
    updatedAt: now.getTime(), objectId: OBJECT_ID, shop: 'custom', title: TITLE,
    iconUrl: icon, libraryHeroImageUrl: img('hero'), libraryImageUrl: img('cover'), logoImageUrl: img('logo'),
    logoPosition: null, coverImageUrl: img('cover'), downloadSources: [],
  });
  console.log(old ? 'updated' : 'added', KEY);
  console.log(JSON.stringify(await read(KEY), null, 1));
} else if (command === 'removekey') {
  const [target] = rest;
  if (!/^custom:[0-9a-f-]{36}$/.test(target ?? '') || target === KEY) {
    console.error('removekey needs the exact key custom:<uuid> of another custom entry');
    process.exit(2);
  }
  const downloads = db.sublevel('downloads', {valueEncoding: 'json'});
  for (const level of [games, assets, downloads]) {
    if (await level.get(target) !== undefined) await level.del(target);
  }
  const left = await read(target);
  const gone = !left.games && !left.gameShopAssets && await downloads.get(target) === undefined;
  console.log(gone ? `removed ${target}` : `still present: ${target}`);
  if (!gone) process.exitCode = 1;
} else if (command === 'remove') {
  await games.del(KEY);
  await assets.del(KEY);
  const left = await read(KEY);
  console.log(left.games || left.gameShopAssets ? `still present: ${KEY}` : `removed ${KEY}`);
} else {
  for (const key of rest.length ? rest : [KEY]) console.log(JSON.stringify(await read(key), null, 1));
}
await db.close();
