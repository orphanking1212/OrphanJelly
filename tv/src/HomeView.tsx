import { useRef } from 'react';
import { get, imageUrl, items, loadSeerr, loadSession, posterUrl, seerrConnected, type Reply } from './api';
import { look, rainIndex, themeIndex } from './theme';
import { Backdrop, Grid, GridState, Rows, RowsState, TabBar, Txt, useModel, type CardData } from './ui';
import { itemSubtitle, type Item } from './util';
import { firstScreen, useActivate, useKeys, type ViewProps } from './views';

type Entry = { kind: 'home' | 'favorites' | 'library' | 'search' | 'seerr' | 'sync' | 'universe' | 'settings'; title: string; id?: string; type?: string };
const before: Entry[] = [{ kind: 'home', title: 'Stream' }, { kind: 'favorites', title: 'Favorites' }];
/** Without a Seerr server Movie Orphanage has nothing to do, so it stays away until one is connected. */
const after = (): Entry[] => [{ kind: 'search', title: 'Search' }, ...(seerrConnected(loadSeerr()) ? [{ kind: 'seerr', title: 'Movie Orphanage' } as Entry] : []), { kind: 'sync', title: 'SyncPlay' }, { kind: 'universe', title: 'Multiverse' }, { kind: 'settings', title: 'Settings' }];

export const cardOf = (it: Item, w: number, h: number): CardData => ({ id: it.Id, type: it.Type ?? '', title: it.Name ?? 'Untitled', sub: itemSubtitle(it), poster: posterUrl(it), w, h });
const homeCard = (it: Item): CardData => ({
  ...(it.Type === 'Episode' ? { ...cardOf(it, 240, 135), poster: imageUrl(it.Id, 500), title: it.SeriesName ?? '', sub: `${itemSubtitle(it)}  ·  ${it.Name}` } : cardOf(it, 140, 210)),
  progress: it.UserData?.PlayedPercentage,
});
export const lookKey = () => `${themeIndex()}.${rainIndex()}`;

export function HomeView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ user: '', entries: [...before, ...after()], nav: 0, section: 0, inContent: false, header: '', status: '', rows: null as RowsState | null, grid: null as GridState | null, all: false, seq: 0, haveViews: false, lib: [] as Item[], libType: '' }));
  const session = loadSession(), loadingViews = useRef(false);

  useActivate(p, () => {
    const user = `${session.server}|${session.userId}|${session.token}`;
    if (user !== m.user) Object.assign(m, { user, entries: [...before, ...after()], nav: 0, section: 0, rows: null, grid: null, all: false, haveViews: false });
    else arrange([...m.entries.filter((e) => before.includes(e) || e.kind === 'library'), ...after()]);
    m.inContent = false;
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
    // The tab under the cursor keeps the cursor when libraries are added.
    arrange([...before, ...libs, ...after()]);
    redraw();
  }

  function arrange(entries: Entry[]) {
    const on = m.entries[m.nav], open = m.entries[m.section];
    m.entries = entries;
    const find = (e: Entry) => Math.max(0, entries.findIndex((x) => x.kind === e.kind && x.id === e.id));
    m.nav = find(on); m.section = find(open);
  }

  async function loadSection() {
    const e = m.entries[m.section], seq = ++m.seq, stale = () => seq !== m.seq;
    Object.assign(m, { all: false, rows: null, grid: null, status: 'Loading...', header: e.title });
    redraw();
    // The libraries may have failed to load, e.g. when the TV woke up before its network did.
    if (!m.haveViews && !loadingViews.current) loadViews();
    const fail = (r: Reply) => { m.status = r.error; redraw(); };
    if (e.kind === 'home') {
      const fields = 'PrimaryImageAspectRatio,Overview';
      const got = await Promise.all([
        get('/Items', { recursive: true, filters: 'IsResumable', mediaTypes: 'Video', includeItemTypes: 'Movie,Episode', sortBy: 'DatePlayed', sortOrder: 'Descending', limit: 12, fields }),
        get('/Shows/NextUp', { limit: 12, fields }),
        get('/Items/Latest', { limit: 16, fields }),
      ]);
      if (stale()) return;
      const rows = ['Continue Watching', 'Next Up', 'Recently Added'].map((title, i) => ({ title, cards: items(got[i]).map(homeCard) })).filter((r) => r.cards.length);
      if (!rows.length) { m.inContent = false; m.status = got.every((r) => !r.ok) ? got[0].error : 'Nothing here yet. Open a library from the menu or try Search.'; redraw(); return; }
      m.rows = new RowsState(rows, 14);
    } else if (e.kind === 'favorites') {
      const r = await get('/Items', { recursive: true, filters: 'IsFavorite', includeItemTypes: 'Movie,Series,Episode,BoxSet', sortBy: 'SortName', sortOrder: 'Ascending', limit: 120, fields: 'PrimaryImageAspectRatio,Overview' });
      if (stale()) return;
      if (!r.ok) return fail(r);
      const list = items(r);
      if (!list.length) { m.status = 'No titles found here yet.'; m.inContent = false; redraw(); return; }
      m.grid = new GridState(list.map((it) => cardOf(it, 190, 280)), 190, 170, 4, 232, 382, 1);
    } else {
      const type = { movies: 'Movie', tvshows: 'Series', boxsets: 'BoxSet' }[e.type ?? ''] ?? 'Movie,Series,BoxSet';
      const r = await get('/Items', { parentId: e.id, recursive: true, includeItemTypes: type, sortBy: 'SortName', sortOrder: 'Ascending', limit: 3000, fields: 'Genres' }, 60000);
      if (stale()) return;
      if (!r.ok) return fail(r);
      m.lib = items(r); m.libType = e.type ?? '';
      if (!m.lib.length) { m.status = 'No titles found here yet.'; m.inContent = false; redraw(); return; }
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
      { title: 'Browse', cards: [{ id: '', type: 'All', title, sub: `${m.lib.length} titles`, poster: '', w: 140, h: 210 }] },
      ...names.sort().map((g) => ({ title: g, cards: groups.get(g)!.map((it) => cardOf(it, 140, 210)) })),
    ], 6);
  }

  firstScreen.set('home', () => !m.inContent);
  useKeys('home', (k) => {
    const content = m.grid ?? m.rows;
    if (!m.inContent) {
      if (k === 'left') m.nav = Math.max(0, m.nav - 1);
      else if (k === 'right') m.nav = Math.min(m.entries.length - 1, m.nav + 1);
      else if (k === 'down') { if (content) { m.inContent = true; m.nav = m.section; } }
      else if (k === 'ok') {
        const e = m.entries[m.nav];
        if (e.kind === 'search') p.go('search');
        else if (e.kind === 'seerr') p.go('search', { seerr: true });
        else if (e.kind === 'universe') p.go('search', { universe: true });
        else if (e.kind === 'settings') p.go('settings');
        else if (e.kind === 'sync') p.sync();
        else { m.section = m.nav; loadSection(); }
      } else return false;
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
    if (k === 'back' || !content?.press(k)) { if (k === 'back' || k === 'up') m.inContent = false; else return false; }
    redraw();
    return true;
  });

  const l = look();
  return (
    <>
      <Backdrop />
      <Txt x={40} y={20} w={500} s="medium" b c={l.accent}>{l.brand}</Txt>
      <Txt x={940} y={24} w={300} lines={2} s="smallest" align="right" c={l.muted}>{`${session.userName} · ${session.server}`}</Txt>
      <TabBar x={40} y={66} labels={m.entries.map((e) => e.title)} at={m.nav} focused={!m.inContent} />
      <Txt x={40} y={122} w={370} s="large" b c={l.head}>{m.header}</Txt>
      <Txt x={420} y={128} w={820} c={l.muted}>{m.status}</Txt>
      {m.grid ? <Grid key={m.grid.key} s={m.grid} focused={m.inContent} lookKey={lookKey()} /> : m.rows ? <Rows key={m.rows.key} s={m.rows} focused={m.inContent} lookKey={lookKey()} /> : null}
    </>
  );
}
