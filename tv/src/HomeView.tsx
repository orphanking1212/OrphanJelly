import { useRef } from 'react';
import { forKids, get, imageUrl, items, loadSeerr, loadSession, posterUrl, seerrConnected, type Reply } from './api';
import { kids, kidsAges } from './kids';
import { recommendations } from './recommend';
import { shuffled, visit } from './shuffle';
import { flush, placeSaved } from './watch';
import { look, rainIndex, themeIndex } from './theme';
import { Backdrop, Box, Chips, Grid, GridState, Letter, Rows, RowsState, Tabs, Txt, useModel, type CardData } from './ui';
import { itemSubtitle, type Item } from './util';
import { firstScreen, useActivate, useKeys, type ViewProps } from './views';

type Entry = { kind: 'home' | 'favorites' | 'library' | 'kids'; title: string; id?: string; type?: string };
type Tab = { kind: 'stream' | 'kids' | 'seerr' | 'universe' | 'search' | 'sync' | 'settings' | 'profile'; title: string };
const home: Entry = { kind: 'home', title: 'Home' }, favorites: Entry = { kind: 'favorites', title: 'Favorites' }, kidsRow: Entry = { kind: 'kids', title: 'Kids' };
/** The top bar. Without a Seerr server Movie Orphanage has nothing to do, so it stays away until one is connected. */
const topTabs = (): Tab[] => [
  { kind: 'stream', title: 'Stream' },
  ...(kids.on ? [] : [{ kind: 'kids', title: 'Kids' } as Tab]),
  ...(!kids.on && seerrConnected(loadSeerr()) ? [{ kind: 'seerr', title: 'Movie Orphanage' } as Tab] : []),
  { kind: 'universe', title: 'Multiverse' }, { kind: 'search', title: 'Search' }, { kind: 'sync', title: 'SyncPlay' },
  ...(kids.on ? [] : [{ kind: 'settings', title: 'Settings' } as Tab]),
  { kind: 'profile', title: '' },
];
const order = ['movies', 'tvshows'];
const rank = (e: Entry) => (order.indexOf(e.type ?? '') + 1) || 9;
/** One library of a kind is simply called Movies or TV Shows; several keep their own names. */
function named(libs: Entry[]) {
  const only = (type: string) => libs.filter((l) => l.type === type).length === 1;
  return [...libs].sort((a, b) => rank(a) - rank(b)).map((l) => (l.type === 'movies' && only('movies') ? { ...l, title: 'Movies' } : l.type === 'tvshows' && only('tvshows') ? { ...l, title: 'TV Shows' } : l));
}

export const cardOf = (it: Item, w: number, h: number): CardData => ({ id: it.Id, type: it.Type ?? '', title: it.Name ?? 'Untitled', sub: itemSubtitle(it), poster: posterUrl(it), w, h });
const homeCard = (it: Item): CardData => ({
  ...(it.Type === 'Episode' ? { ...cardOf(it, 240, 135), poster: imageUrl(it.Id, 500), title: it.SeriesName ?? '', sub: `${itemSubtitle(it)}  ·  ${it.Name}` } : cardOf(it, 140, 210)),
  progress: it.UserData?.PlayedPercentage,
});
export const lookKey = () => `${themeIndex()}.${rainIndex()}`;

export function HomeView(p: ViewProps) {
  // The cursor is on the top bar, on the row of Stream's sections under it, or on the titles.
  const [m, redraw] = useModel(() => ({ user: '', tabs: topTabs(), tab: 0, open: 'stream' as 'stream' | 'kids', subs: [home, favorites], sub: 0, section: 0, level: 'sub' as 'top' | 'sub' | 'content', status: '', rows: null as RowsState | null, grid: null as GridState | null, all: false, seq: 0, haveViews: false, lib: [] as Item[], libType: '' }));
  const session = loadSession(), loadingViews = useRef(false);

  useActivate(p, () => {
    const user = [session.server, session.userId, session.token, kids.on, kids.age, kids.unrated].join('|');
    if (user !== m.user) Object.assign(m, { user, tab: 0, open: 'stream', subs: [home, favorites], sub: 0, section: 0, level: 'sub', rows: null, grid: null, all: false, haveViews: false });
    m.tabs = topTabs();
    m.tab = Math.max(0, m.tabs.findIndex((t) => t.kind === m.open));
    if (m.level === 'content') m.level = m.open === 'stream' ? 'sub' : 'top';
    if (!m.haveViews && !loadingViews.current) loadViews();
    if (p.payload.refresh !== false || (!m.rows && !m.grid)) loadSection();
    redraw();
  });

  async function loadViews() {
    const user = m.user;
    loadingViews.current = true;
    const r = await get('/UserViews');
    loadingViews.current = false;
    if (m.user !== user) return loadViews();
    if (!r.ok) return;
    m.haveViews = true;
    const libs = items(r).filter((l) => !['music', 'books'].includes((l.CollectionType ?? '').toLowerCase()))
      .map((l): Entry => ({ kind: 'library', title: l.Name ?? 'Library', id: l.Id, type: (l.CollectionType ?? '').toLowerCase() }));
    // The section under the cursor keeps the cursor when libraries are added.
    const on = m.subs[m.sub], open = m.subs[m.section];
    m.subs = [home, ...named(libs), favorites];
    const find = (e: Entry) => Math.max(0, m.subs.findIndex((x) => x.kind === e.kind && x.id === e.id));
    m.sub = find(on); m.section = find(open);
    redraw();
  }

  async function loadSection() {
    const e = m.open === 'kids' ? kidsRow : m.subs[m.section], seq = ++m.seq, stale = () => seq !== m.seq;
    Object.assign(m, { all: false, rows: null, grid: null, status: 'Loading...' });
    redraw();
    // The libraries may have failed to load, e.g. when the TV woke up before its network did.
    if (!m.haveViews && !loadingViews.current) loadViews();
    const fail = (r: Reply) => { m.status = r.error; redraw(); };
    if (e.kind === 'home') {
      visit();
      // What was watched a moment ago belongs in Continue Watching.
      await placeSaved(); await flush();
      if (stale()) return;
      const fields = 'PrimaryImageAspectRatio,Overview';
      const got = await Promise.all([
        get('/Items', { recursive: true, filters: 'IsResumable', mediaTypes: 'Video', includeItemTypes: 'Movie,Episode', sortBy: 'DatePlayed', sortOrder: 'Descending', limit: 12, fields }),
        get('/Shows/NextUp', { limit: 12, fields }),
        get('/Items/Latest', { limit: 48, fields }).then((r) => (r.ok ? { ...r, data: shuffled(items(r), 'latest').slice(0, 16) } : r)),
      ]);
      if (stale()) return;
      const rows = ['Continue Watching', 'Next Up', 'Recently Added'].map((title, i) => ({ title, cards: items(got[i]).map(homeCard) })).filter((r) => r.cards.length);
      const more = recommendations().then((list) => list.map((r) => ({ title: r.title, cards: r.list.map(homeCard) })), () => []);
      if (!rows.length) rows.push(...(await more));
      else more.then((late) => { if (!stale() && m.rows) { m.rows.add(late); redraw(); } });
      if (stale()) return;
      if (!rows.length) { if (m.level === 'content') m.level = 'sub'; m.status = got.every((r) => !r.ok) ? got[0].error : 'Nothing here yet. Open a library from the menu or try Search.'; redraw(); return; }
      m.rows = new RowsState(rows, 14);
    } else if (e.kind === 'kids') {
      const r = await get('/Items', { recursive: true, includeItemTypes: 'Movie,Series', sortBy: 'SortName', sortOrder: 'Ascending', limit: 3000 }, 60000);
      if (stale()) return;
      if (!r.ok) return fail(r);
      const list = items({ ...r, data: await forKids(r.data) });
      if (stale()) return;
      if (!list.length) { m.status = `Nothing here for ${ageLabel()}. Change the age in Settings > Kids profile.`; if (m.level === 'content') m.level = 'top'; redraw(); return; }
      m.rows = new RowsState([['Movies', 'Movie'], ['TV Shows', 'Series']].map(([title, type]) => ({ title, cards: shuffled(list, title).filter((it) => it.Type === type).map((it) => cardOf(it, 140, 210)) })).filter((x) => x.cards.length), 14);
    } else if (e.kind === 'favorites') {
      const r = await get('/Items', { recursive: true, filters: 'IsFavorite', includeItemTypes: 'Movie,Series,Episode,BoxSet', sortBy: 'SortName', sortOrder: 'Ascending', limit: 120, fields: 'PrimaryImageAspectRatio,Overview' });
      if (stale()) return;
      if (!r.ok) return fail(r);
      const list = items(r);
      if (!list.length) { m.status = 'No titles found here yet.'; if (m.level === 'content') m.level = 'sub'; redraw(); return; }
      m.grid = new GridState(list.map((it) => cardOf(it, 190, 280)), 190, 170, 4, 232, 382, 1);
    } else {
      const type = { movies: 'Movie', tvshows: 'Series', boxsets: 'BoxSet' }[e.type ?? ''] ?? 'Movie,Series,BoxSet';
      const r = await get('/Items', { parentId: e.id, recursive: true, includeItemTypes: type, sortBy: 'SortName', sortOrder: 'Ascending', limit: 3000, fields: 'Genres' }, 60000);
      if (stale()) return;
      if (!r.ok) return fail(r);
      m.lib = items(r); m.libType = e.type ?? '';
      if (!m.lib.length) { m.status = 'No titles found here yet.'; if (m.level === 'content') m.level = 'sub'; redraw(); return; }
      if (e.type === 'boxsets' && !(await borrowGenres(stale))) return;
      m.rows = genreRows();
    }
    m.status = '';
    redraw();
  }

  /** Collections often carry no genre, so borrow the commonest one inside. */
  async function borrowGenres(stale: () => boolean) {
    const queue = m.lib.filter((it) => !it.Genres?.length);
    let left = queue.length;
    const work = async () => {
      for (let box = queue.shift(); box && !stale(); box = queue.shift()) {
        const count: { [g: string]: number } = {};
        items(await get('/Items', { parentId: box.Id, fields: 'Genres' })).forEach((it) => it.Genres?.forEach((g) => { count[g] = (count[g] ?? 0) + 1; }));
        const best = Object.keys(count).sort((a, b) => count[b] - count[a])[0];
        if (best) box.Genres = [best];
        left--;
        if (!stale()) { m.status = `Sorting collections by genre, ${left} left...`; redraw(); }
      }
    };
    await Promise.all([work(), work(), work(), work()]);
    return !stale();
  }

  function genreRows() {
    const groups = new Map<string, Item[]>();
    for (const it of m.lib) { const g = it.Genres?.[0] ?? 'Other'; groups.set(g, [...(groups.get(g) ?? []), it]); }
    const title = m.libType === 'movies' ? 'All Movies' : m.libType === 'tvshows' ? 'All Shows' : 'All Collections';
    const names: string[] = []; groups.forEach((_, g) => names.push(g));
    return new RowsState([
      { title, cards: [{ id: '', type: 'All', title: 'All titles', sub: `${m.lib.length} titles`, poster: '', w: 140, h: 210 }, ...shuffled(m.lib, 'all').slice(0, 20).map((it) => cardOf(it, 140, 210))] },
      ...names.sort().map((g) => ({ title: g, cards: shuffled(groups.get(g)!, g).map((it) => cardOf(it, 140, 210)) })),
    ], 6);
  }

  firstScreen.set('home', () => m.level === 'top');
  useKeys('home', (k) => {
    const content = m.grid ?? m.rows, above = m.open === 'stream' ? 'sub' : 'top';
    if (m.level === 'top') {
      if (k === 'left') m.tab = Math.max(0, m.tab - 1);
      else if (k === 'right') m.tab = Math.min(m.tabs.length - 1, m.tab + 1);
      else if (k === 'down') { m.tab = m.tabs.findIndex((t) => t.kind === m.open); if (m.open === 'stream') m.level = 'sub'; else if (content) m.level = 'content'; }
      else if (k === 'ok') {
        const t = m.tabs[m.tab].kind;
        if (t === 'search') p.go('search');
        else if (t === 'seerr') p.go('search', { seerr: true });
        else if (t === 'universe') p.go('search', { universe: true });
        else if (t === 'settings') p.go('settings');
        else if (t === 'profile') p.go('profiles');
        else if (t === 'sync') p.sync();
        else { m.open = t; loadSection(); }
      } else return false;
      redraw();
      return true;
    }
    if (m.level === 'sub') {
      if (k === 'left') m.sub = Math.max(0, m.sub - 1);
      else if (k === 'right') m.sub = Math.min(m.subs.length - 1, m.sub + 1);
      else if (k === 'up' || k === 'back') { m.sub = m.section; m.level = 'top'; }
      else if (k === 'down') { if (content) { m.level = 'content'; m.sub = m.section; } }
      else if (k === 'ok') { m.section = m.sub; loadSection(); }
      else return false;
      redraw();
      return true;
    }
    if (k === 'ok') {
      const c = content?.card;
      if (c?.type === 'All') { m.all = true; m.grid = new GridState(m.lib.map((it) => cardOf(it, 136, 204)), 56, 164, 7, 170, 264, 2); redraw(); }
      else if (c) p.go('details', { item: c.id });
      return true;
    }
    if (k === 'back' && m.all) { m.all = false; m.grid = null; redraw(); return true; }
    if (k === 'back' || !content?.press(k)) { if (k === 'back' || k === 'up') m.level = above; else return false; }
    redraw();
    return true;
  });

  const l = look(), inContent = m.level === 'content', profile = m.tabs.length - 1, onProfile = m.level === 'top' && m.tab === profile;
  const initial = (kids.on ? 'K' : session.userName[0] ?? '?').toUpperCase();
  return (
    <>
      <Backdrop />
      <Txt x={40} y={14} w={210} h={48} s="medium" mid b c={l.accent}>{l.brand}</Txt>
      <Tabs x={256} y={14} w={900} labels={m.tabs.slice(0, -1).map((t) => t.title)} at={m.tab} open={m.tabs.findIndex((t) => t.kind === m.open)} focused={m.level === 'top'} />
      <Box x={1188} y={10} w={52} h={52} r={26} c={onProfile ? l.text : undefined}><Box x={4} y={4} w={44} h={44} r={22} c={kids.on ? '#FBBF24' : l.accent}><Letter w={44} h={44} size={22} c={kids.on ? '#1F1300' : l.on}>{initial}</Letter></Box></Box>
      {m.open === 'stream' ? <Chips x={40} y={78} w={1200} labels={m.subs.map((e) => e.title)} at={m.sub} open={m.section} focused={m.level === 'sub'} />
        : <Txt x={44} y={78} w={1100} h={38} mid c={l.muted}>{`Titles for ${ageLabel()}. The Kids profile shows only these.`}</Txt>}
      <Txt x={44} y={130} w={1190} c={l.muted}>{m.status}</Txt>
      {m.grid ? <Grid key={m.grid.key} s={m.grid} focused={inContent} lookKey={lookKey()} /> : m.rows ? <Rows key={m.rows.key} s={m.rows} focused={inContent} lookKey={lookKey()} /> : null}
    </>
  );
}
const ageLabel = () => (kidsAges.find(([a]) => a === kids.age) ?? kidsAges[2])[1].replace(/^up to (\d+)/, 'kids up to $1');
