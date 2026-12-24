import assert from 'node:assert/strict';
import { test } from 'node:test';
import { build } from 'esbuild';

const load = async (file) => {
  const r = await build({ entryPoints: [file], bundle: true, write: false, format: 'esm', resolveExtensions: ['.web.tsx', '.web.ts', '.tsx', '.ts', '.js'], platform: 'browser' });
  return import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
};
const film = (Id, Name, ProductionYear, Genres = []) => ({ Id, Name, ProductionYear, Genres, Type: 'Movie' });

test('universes: branches, timeline order, and nothing dropped', async () => {
  const { groupUniverses } = await load('src/universe.ts');
  const all = [film('1', 'Joker', 2019), film('2', 'The Dark Knight', 2008), film('3', 'Harry Potter and the Goblet of Fire', 2005), film('4', 'Harry Potter and the Chamber of Secrets', 2002),
    film('5', 'Star Wars', 1977), film('6', 'Rogue One: A Star Wars Story', 2016), film('7', 'Some Film', 2000, ['Comedy']), film('8', 'Nothing Known', 2001)];
  const u = groupUniverses(all, undefined, [], []), by = (n) => u.find((x) => x.name === n);
  assert.ok(by('DC Universe').arcs.some((a) => a.title === 'Joker' && a.items[0].Id === '1'));
  assert.deepEqual(by('Wizarding World').arcs.map((a) => [a.title, a.items.map((i) => i.Id)]), [['Harry Potter', ['4', '3']]]);
  assert.deepEqual(by('Star Wars').items.map((i) => i.Id), ['6', '5']);
  assert.deepEqual(by('Star Wars').release.map((i) => i.Id), ['5', '6']);
  assert.equal(by('Comedy Cluster').items[0].Id, '7');
  assert.equal(new Set(u.flatMap((x) => x.items.map((i) => i.Id))).size, all.length);
});

test('universes: names, hiding and playlists saved by the main app', async () => {
  const { groupUniverses } = await load('src/universe.ts');
  const a = film('1', 'Star Wars', 1977), b = film('2', 'Rogue One', 2016), c = film('3', 'Reacher', 2012);
  const u = groupUniverses([a, b, c], { names: { 'Star Wars': 'Galaxy' }, hidden: { Reacher: true } }, [], [{ Id: 'p', Name: 'Star Wars | Timeline', items: [a, b] }]);
  assert.deepEqual(u.map((x) => x.name), ['Galaxy']);
  assert.deepEqual(u[0].items.map((i) => i.Id), ['1', '2']);
});

test('Fire TV playlist reading', async () => {
  const { parsePlaylist } = await load('src/hls.kepler.ts');
  const p = parsePlaylist('#EXTM3U\n#EXT-X-MAP:URI="hls1/main/-1.mp4?a=1"\n#EXTINF:6.0, nodesc\nhls1/main/0.mp4?a=1\n#EXTINF:3.5\n/x/1.mp4\n#EXT-X-ENDLIST', 'http://s:1/Videos/9/main.m3u8?b=2');
  assert.equal(p.init, 'http://s:1/Videos/9/hls1/main/-1.mp4?a=1');
  assert.deepEqual(p.pieces, [{ url: 'http://s:1/Videos/9/hls1/main/0.mp4?a=1', from: 0, to: 6 }, { url: 'http://s:1/x/1.mp4', from: 6, to: 9.5 }]);
});

test('what people type leads to Seerr', async () => {
  const { seerrAddresses } = await load('src/util.ts');
  for (const [typed, want] of Object.entries({ '192.168.1.10': 'http://192.168.1.10:5055', 'nas:5055/': 'http://nas:5055', 'seerr.example.com': 'https://seerr.example.com', 'HTTPS://seerr.example.com/login?x=1': 'https://seerr.example.com',
    'https://example.com/seerr/discover/movies': 'https://example.com/seerr', 'example.com/requests/': 'https://example.com/requests', '[fd00::1]:5055': 'http://[fd00::1]:5055' })) assert.ok(seerrAddresses(typed).includes(want), typed);
  assert.ok(seerrAddresses('https://a.b/x').every((a) => a.startsWith('https://')));
  assert.deepEqual([seerrAddresses(' '), seerrAddresses('http://')], [[], []]);
});

test('kids mode: ages of ratings', async () => {
  const { ratingAge } = await load('src/kids.ts'), { readFileSync } = await import('node:fs');
  for (const [r, age] of Object.entries(JSON.parse(readFileSync('../test/ratings.json')))) assert.equal(ratingAge(r) ?? null, age, r);
});

test('search: mistakes, short forms and half words find the title', async () => {
  const { rank, words } = await load('src/match.ts'), { readFileSync } = await import('node:fs');
  const d = JSON.parse(readFileSync('../test/search.json')), all = d.titles.map((Name) => ({ it: { Id: Name, Name, Type: 'Movie' }, words: words(Name) }));
  const wrong = Object.entries(d.first).filter(([q, t]) => rank(q, all)[0]?.it.Name !== t).map(([q]) => [q, rank(q, all).slice(0, 3).map((h) => [h.it.Name, h.score])]);
  assert.deepEqual(wrong, []);
  for (const q of d.none) assert.deepEqual(rank(q, all), [], q);
});

test('skips add up to five minutes, the time bar has no limit and speeds up', async () => {
  const { addSeek, seekSum } = await load('src/seek.ts');
  const press = (n, dir, bar, from, end) => { let s; for (let i = 0; i < n; i++) s = addSeek(s, dir, bar, from, end); return s; };
  assert.equal(seekSum(press(3, 1, false, 100, 7200)), '+30 s');
  assert.equal(press(99, 1, false, 100, 7200).to, 400);
  assert.equal(press(99, -1, false, 1000, 7200).to, 700);
  assert.equal(press(4, -1, false, 15, 7200).to, 0);
  assert.equal(press(20, 1, false, 100, 160).to, 159);
  let s = press(3, 1, false, 100, 7200); s = addSeek(s, -1, false, 0, 7200); assert.equal(seekSum(s), '+20 s');
  assert.equal(press(5, 1, true, 100, 7200).to, 150);
  assert.equal(press(20, 1, true, 100, 7200).to, 100 + 50 + 300 + 300);
  assert.equal(press(400, 1, true, 100, 7200).to, 7199);
});
