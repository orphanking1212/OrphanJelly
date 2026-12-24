import { get, items, loadSeerr, posterUrl, seerr, seerrConnected } from './api';
import { cardOf, lookKey } from './HomeView';
import { loadTitles, search as findTitles, suggest } from './search';
import { look } from './theme';
import { Backdrop, Box, Grid, GridState, Pic, TabBar, Txt, ask, typeText, useModel, type CardData } from './ui';
import { groupUniverses, type Collection, type Config, type Universe } from './universe';
import type { Item } from './util';
import { useActivate, useKeys, type ViewProps } from './views';

type Result = { id: number; kind: string; name: string; state: number };
const tabs = ['Discover', 'Requests', 'Trending', 'Movies', 'TV Shows', 'Search'];
const paths = ['trending', '', 'trending', 'movies', 'tv'];
const hues = ['#FF5D73', '#FFB547', '#4FD18B', '#45C4F0', '#9B82FF', '#F47FD0'];
const zooms = [{ rows: 6, w: 40, h: 58, row: 76, step: 46, n: 18 }, { rows: 3, w: 90, h: 131, row: 152, step: 108, n: 8 }, { rows: 2, w: 140, h: 204, row: 228, step: 158, n: 5 }];
const tmdb = (path?: string) => (path ? `https://image.tmdb.org/t/p/w342${path}` : '');
const grid5 = (cards: CardData[]) => new GridState(cards, 70, 224, 5, 232, 382, 1);

export function SearchView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ mode: 'search' as 'search' | 'seerr' | 'universe', query: '', status: '', grid: null as GridState | null, inGrid: false, tab: 0, results: [] as Result[], seq: 0,
    universes: [] as Universe[], open: null as Universe | null, last: '', arc: 0, col: 0, zoom: 0, guide: false }));
  const say = (t: string) => { m.status = t; redraw(); };

  useActivate(p, () => {
    if (p.payload.resume) return;
    m.seq++;
    Object.assign(m, { mode: p.payload.universe ? 'universe' : p.payload.seerr ? 'seerr' : 'search', query: '', grid: null, inGrid: false, tab: 0, open: null, status: 'Select the search box to find movies, shows and episodes.' });
    if (m.mode === 'search') loadTitles();
    if (m.mode === 'universe') loadUniverses();
    if (m.mode === 'seerr') { if (seerrConnected(loadSeerr())) discover('/api/v1/discover/trending'); else m.status = 'Seerr is not connected. Connect it in Settings.'; }
    redraw();
  });

  const openKeyboard = () => typeText('Search', m.query, m.mode === 'seerr' ? 'Movies and shows to request' : 'Movies, shows and episodes', (v) => {
    const q = (v ?? '').replace(/\s+/g, ' ').trim();
    if (!q) return;
    m.query = q;
    if (m.mode === 'seerr') discover('/api/v1/search', { query: q }, true); else search();
  }, false, m.mode === 'search' ? suggest : undefined);

  async function search() {
    const seq = ++m.seq;
    m.grid = null;
    say(`Searching for "${m.query}"...`);
    // Titles come from the list this app keeps, which forgives mistakes; the server knows the episodes.
    const [r] = await Promise.all([get('/Items', { searchTerm: m.query, recursive: true, includeItemTypes: 'Movie,Series,Episode,BoxSet', sortBy: 'SortName', sortOrder: 'Ascending', limit: 80, fields: 'PrimaryImageAspectRatio,Overview' }), loadTitles()]);
    if (seq !== m.seq) return;
    const hits = findTitles(m.query).slice(0, 80), known = new Set(hits.map((h) => h.it.Id)), rest = items(r).filter((it) => !known.has(it.Id));
    const list = [...hits.map((h) => h.it), ...rest];
    const guessed = hits.length > 0 && hits[0].score < 72 && !rest.length;
    m.inGrid = list.length > 0;
    m.grid = list.length ? grid5(list.map((it) => cardOf(it, 190, 280))) : null;
    say(!r.ok && !list.length ? r.error : guessed ? `Closest titles to "${m.query}"` : list.length ? '' : `No results for "${m.query}".`);
  }

  // ---- Seerr
  async function discover(path: string, params?: { query: string }, toGrid = false) {
    const seq = ++m.seq;
    say('Loading from Seerr...');
    const r = await seerr(loadSeerr(), 'GET', path, params);
    if (seq !== m.seq) return;
    if (!r.ok) return say(`Seerr: ${r.error}`);
    const cards: CardData[] = [];
    m.results = [];
    for (const x of r.data?.results ?? []) {
      if (x.mediaType !== 'movie' && x.mediaType !== 'tv') continue;
      const name = x.title ?? x.name ?? 'Untitled', state = x.mediaInfo?.status ?? 1, year = (x.releaseDate ?? x.firstAirDate ?? '').slice(0, 4);
      m.results.push({ id: x.id, kind: x.mediaType, name, state });
      cards.push({ id: String(x.id), type: x.mediaType, title: name, sub: (x.mediaType === 'tv' ? 'TV' : 'Movie') + (year ? ` · ${year}` : ''), poster: tmdb(x.posterPath), w: 190, h: 280, badge: state > 1 ? state : undefined });
    }
    m.grid = cards.length ? grid5(cards) : null;
    // Picking a tab keeps the focus on the bar; a typed search goes to results.
    m.inGrid = toGrid && cards.length > 0;
    say(cards.length ? '' : 'No results.');
  }
  async function requests() {
    const seq = ++m.seq, se = loadSeerr();
    say('Loading requests...');
    const r = await seerr(se, 'GET', '/api/v1/request', { take: 15, sort: 'added' });
    if (seq !== m.seq) return;
    if (!r.ok) return say('Could not load requests.');
    const list: any[] = r.data?.results ?? [];
    m.results = []; m.grid = null;
    // requests carry only an id, so titles are fetched one at a time
    for (const q of list) {
      const d = (await seerr(se, 'GET', `/api/v1/${q.media.mediaType}/${q.media.tmdbId}`)).data;
      if (seq !== m.seq) return;
      if (!d) continue;
      const name = d.title ?? d.name ?? 'Untitled';
      m.results.push({ id: q.media.tmdbId, kind: q.media.mediaType, name, state: q.media.status });
      const card: CardData = { id: String(q.media.tmdbId), type: q.media.mediaType, title: name, sub: `${q.requestedBy?.displayName ?? ''} · ${(q.createdAt ?? '').slice(0, 10)}`, poster: tmdb(d.posterPath), w: 190, h: 280, badge: q.media.status };
      if (m.grid) (m.grid as GridState).cards = [...(m.grid as GridState).cards, card]; else m.grid = grid5([card]);
      say('');
    }
    if (!m.results.length) say('No results.');
  }
  function request() {
    const x = m.results[m.grid!.i];
    if (!x) return;
    if ([2, 3, 5].includes(x.state)) return say(`${x.name} is already available or requested.`);
    ask('Request', `Request ${x.name}?`, ['Request', 'Cancel'], async (i) => {
      if (i) return;
      const r = await seerr(loadSeerr(), 'POST', '/api/v1/request', undefined, { mediaType: x.kind, mediaId: x.id, ...(x.kind === 'tv' ? { seasons: 'all' } : {}) });
      if (r.ok) { x.state = 2; const g = m.grid?.cards; g?.forEach((c, n) => { if (c.id === String(x.id)) g[n] = { ...c, badge: 2 }; }); }
      say(r.ok ? 'Request sent.' : `Request failed: ${r.error}`);
    });
  }

  // ---- Multiverse
  async function loadUniverses() {
    const seq = ++m.seq, stale = () => seq !== m.seq;
    say('Building universes...');
    let config: Config;
    const c = await get('/DisplayPreferences/universes', { client: 'universes' });
    try { config = JSON.parse(c.data?.CustomPrefs?.config); } catch { /* nothing saved */ }
    const r = await get('/Items', { recursive: true, includeItemTypes: 'Movie,Series', sortBy: 'PremiereDate', fields: 'Studios,Genres,ProductionYear' }, 90000);
    if (stale()) return;
    if (!r.ok) return say(r.error);
    const all = items(r), shows = new Map(all.map((it) => [it.Id, it] as [string, Item]));
    const b = await get('/Items', { recursive: true, includeItemTypes: 'BoxSet,Playlist' });
    if (stale()) return;
    const boxes: Collection[] = [], lists: Collection[] = [];
    for (const x of items(b)) (x.Type === 'Playlist' ? lists : boxes).push({ Id: x.Id, Name: x.Name ?? '', items: [] });
    const every = [...boxes, ...lists], queue = [...every];
    let failed = b.ok ? 0 : 1, done = 0;
    const work = async () => {
      for (let col = queue.shift(); col && !stale(); col = queue.shift()) {
        const x = await get('/Items', { parentId: col.Id, fields: 'Studios,Genres,ProductionYear' }, 45000);
        if (!x.ok) failed++;
        // movies and shows only; an episode counts as its show
        for (const it of items(x)) { const one = it.Type === 'Movie' || it.Type === 'Series' ? it : it.SeriesId ? shows.get(it.SeriesId) : undefined; if (one) col.items.push(one); }
        done++;
        if (!stale()) say(`Scanning collections and playlists: ${done} of ${every.length}`);
      }
    };
    await Promise.all([work(), work(), work(), work()]);
    if (stale()) return;
    m.universes = groupUniverses(all, config, boxes, lists);
    if (!m.universes.length) return say('No universes matched your library.');
    showUniverses();
    // Straight to the tree; Back shows every universe.
    openUniverse(m.grid!.i);
    if (failed) say(`${failed} scan requests failed; reopen Multiverse to retry.`);
  }
  function showUniverses() {
    m.open = null; m.inGrid = true;
    m.grid = grid5(m.universes.map((x) => ({ ...cardOf(x.items[0], 190, 280), title: x.name, sub: `${x.items.length} titles` })));
    m.grid.jump(Math.max(0, m.universes.findIndex((x) => x.name === m.last)));
    say('');
  }
  function openUniverse(i: number) {
    const x = m.universes[i];
    if (!x) return;
    Object.assign(m, { open: x, last: x.name, arc: 0, col: 0, guide: false });
    redraw();
  }
  function playOrder(list: Item[]) {
    const at = list.findIndex((it) => !it.UserData?.Played);
    p.go('player', { play: { queue: list.slice(Math.max(0, at)).map((it) => ({ id: it.Id, type: it.Type ?? '' })), title: 'Universe', from: 'search' } });
  }
  // Not every TV remote has the Roku's zoom keys, so zoom is a button here too.
  const treeButtons = ['Zoom', 'Play by release order', 'Play by timeline order'];
  function treeKey(k: string): boolean {
    const u = m.open!, arcs = u.arcs;
    if (k === 'back') { if (m.guide) m.guide = false; else showUniverses(); }
    else if (k === 'options') m.guide = !m.guide;
    else if (k === 'rewind') m.zoom = Math.max(0, m.zoom - 1);
    else if (k === 'forward') m.zoom = Math.min(2, m.zoom + 1);
    else if (k === 'up') { if (m.arc >= 0) { m.arc--; m.col = m.arc < 0 ? 1 : 0; } }
    else if (k === 'down') { if (m.arc < arcs.length - 1) { m.arc++; m.col = 0; } }
    else if (k === 'left') m.col = Math.max(0, m.col - 1);
    else if (k === 'right') m.col = Math.min((m.arc < 0 ? treeButtons.length : arcs[m.arc].items.length) - 1, m.col + 1);
    else if (k === 'ok') {
      if (m.arc < 0) { if (m.col === 0) m.zoom = (m.zoom + 1) % 3; else playOrder(m.col === 1 ? u.release : u.items); }
      else p.go('details', { item: arcs[m.arc].items[m.col].Id });
    } else return false;
    redraw();
    return true;
  }

  useKeys('search', (k) => {
    if (m.mode === 'universe' && m.open) return treeKey(k);
    if (m.inGrid && m.grid) {
      if (k === 'back') { if (m.mode === 'universe') p.back(); else m.inGrid = false; }
      else if (k === 'ok') {
        if (m.mode === 'universe') openUniverse(m.grid.i);
        else if (m.mode === 'seerr') request();
        else if (m.grid.card) p.go('details', { item: m.grid.card.id });
      } else if (!m.grid.press(k)) { if (k === 'up' && m.mode !== 'universe') m.inGrid = false; else return false; }
      redraw();
      return true;
    }
    if (k === 'back') p.back();
    else if (k === 'down') { if (m.grid) m.inGrid = true; }
    else if (m.mode === 'seerr') {
      if (k === 'left') m.tab = Math.max(0, m.tab - 1);
      else if (k === 'right') m.tab = Math.min(tabs.length - 1, m.tab + 1);
      else if (k === 'ok' && seerrConnected(loadSeerr())) { if (m.tab === 5) openKeyboard(); else if (m.tab === 1) requests(); else discover(`/api/v1/discover/${paths[m.tab]}`); }
      else return false;
    } else if (k === 'ok' && m.mode === 'search') openKeyboard();
    else return false;
    redraw();
    return true;
  });

  const l = look(), u = m.mode === 'universe' ? m.open : null;
  const chosen = u && m.arc >= 0 ? u.arcs[m.arc].items[m.col] : undefined;
  return (
    <>
      <Backdrop />
      <Txt x={60} y={32} w={1160} s="large" b c={l.head}>{u ? u.name : m.mode === 'universe' ? 'Multiverse' : m.mode === 'seerr' ? 'Movie Orphanage' : 'Search'}</Txt>
      {m.mode === 'search' && <Txt x={60} y={100} w={1160} h={60} s="medium" mid b={!m.inGrid} c={m.inGrid ? l.text : l.accent}>{`Search: ${m.query || '(press OK to type)'}`}</Txt>}
      {m.mode === 'seerr' && <TabBar x={60} y={108} barWidth={1160} labels={tabs} at={m.tab} focused={!m.inGrid} />}
      <Txt x={60} y={176} w={1160} c={l.muted}>{!u ? m.status : m.status || (chosen ? `${u.arcs[m.arc].title}  >  ${chosen.Name}  ${chosen.ProductionYear ?? ''}` : m.col === 0 ? 'OK makes the pictures bigger or smaller' : 'OK starts at your first unwatched title')}</Txt>
      {u ? Tree() : m.grid && <Grid key={m.grid.key} s={m.grid} focused={m.inGrid} lookKey={lookKey()} />}
    </>
  );

  /** A trunk with one colored branch per arc; zoom picks the size. */
  function Tree() {
    const arcs = u!.arcs, z = zooms[m.zoom], top = Math.max(0, m.arc - z.rows + 1);
    return (
      <>
        {arcs.slice(top, top + z.rows).map((a, n) => {
          const r = top + n, hue = hues[r % 6], y = 224 + n * z.row, mid = Math.floor(z.h / 2), first = r === m.arc ? Math.max(0, m.col - z.n + 1) : 0;
          return (
            <Box key={r} y={y}>
              <Box x={70} w={8} h={r === arcs.length - 1 ? mid : z.row} c={l.muted} />
              <Box x={78} y={mid} w={242} h={5} c={hue} />
              <Txt x={90} y={mid - 24} w={220} s="smallest" b c={l.text}>{`${a.title} (${a.items.length})`}</Txt>
              {a.items.slice(first, first + z.n).map((it, i) => {
                const x = 320 + i * z.step, on = r === m.arc && first + i === m.col;
                return (
                  <Box key={it.Id}>
                    {i > 0 && <Box x={x - z.step + z.w} y={mid} w={z.step - z.w} h={5} c={hue} />}
                    {on && <Box x={x - 5} y={-3} w={z.w + 10} h={z.h + 10} c={l.text} />}
                    <Box x={x - 2} w={z.w + 4} h={z.h + 4} c={hue} />
                    <Box x={x} y={2} w={z.w} h={z.h} c={l.card} />
                    <Pic x={x} y={2} w={z.w} h={z.h} src={posterUrl(it)} />
                  </Box>
                );
              })}
            </Box>
          );
        })}
        {treeButtons.map((t, i) => { const on = m.arc < 0 && m.col === i, w = i ? 296 : 130, x = i ? 290 + i * 310 : 460; return <Box key={t} x={x} y={108} w={w} h={48} c={on ? l.accent : l.muted}><Txt w={w} h={48} s="smallest" b mid align="center" c={on ? l.on : l.bg}>{t}</Txt></Box>; })}
        {m.guide && <Box x={290} y={250} w={700} h={340} c={l.bg}><Box w={700} h={6} c={l.accent} />
          <Txt x={40} y={30} w={620} lines={10} c={l.text}>{'Getting around\n\nRewind: zoom out\nFast forward: zoom in\nUp / Down: change arc\nLeft / Right: move along an arc\nOK: details    Back: close this guide'}</Txt></Box>}
      </>
    );
  }
}
