import { api, choiceLabel, foundSubtitles, get, imageUrl, items, languageName, languages, loadSession, newSubtitle, posterUrl, qualities, sameTrack, subtitlePath, subtitleProblem, tracksOf, videoChoices, wantedSubtitleLanguage, type Found, type Tracks } from './api';
import { moreKey } from './platform';
import { moreLikeThis } from './recommend';
import { look } from './theme';
import { cardOf, lookKey } from './HomeView';
import type { IconName } from './icons';
import { placeSaved } from './watch';
import { Backdrop, Box, Pic, RoundButton, Rows, RowsState, Txt, useModel, type Row } from './ui';
import { formatTime, resumeSeconds, runLength, TICKS, type Item } from './util';
import { useActivate, useKeys, type ViewProps } from './views';

type Line = { title: string; run(): void };
type Act = { id: string; icon: IconName; title: string; wide?: boolean; run(): void };
type Pick = '' | 'season' | 'audio' | 'subs' | 'video' | 'found' | 'language';

/** The season with the next episode to watch; specials only when there is nothing else. */
function startSeason(seasons: Item[]) {
  const real = seasons.filter((s) => (s.IndexNumber ?? 1) > 0);
  return real.find((s) => !s.UserData?.Played) ?? real[0] ?? seasons[0];
}

export function DetailsView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ id: '', item: undefined as Item | undefined, seasons: [] as Item[], season: '', list: [] as Item[], more: [] as Item[], trail: [] as string[], status: '', act: 'play', onRows: false, rows: undefined as RowsState | undefined, seq: 0,
    tracks: undefined as Tracks | undefined, tracksFor: '', source: '', audio: undefined as number | undefined, sub: undefined as number | undefined, quality: 0,
    pick: '' as Pick, pickAt: 0, found: [] as Found[], language: '', subSeq: 0 }));
  const say = (t: string) => { m.status = t; redraw(); };

  useActivate(p, () => {
    if (p.payload.returning && m.id) { m.pick = ''; load(); return; } // back from the player: same page, fresh watched state
    m.trail = [];
    show(p.payload.item ?? '');
  });

  function show(id: string) {
    Object.assign(m, { id, item: undefined, seasons: [], season: '', list: [], more: [], act: 'play', onRows: false, rows: undefined, pick: '', status: 'Loading details...', subSeq: m.subSeq + 1 });
    redraw();
    load();
  }
  const open = (id: string) => { m.trail.push(m.id); show(id); };

  async function load() {
    const seq = ++m.seq, stale = () => seq !== m.seq;
    await placeSaved();
    if (stale()) return;
    const r = await get(`/Items/${m.id}`, { fields: 'Overview,MediaSources,MediaStreams,Genres,People,Studios,ProductionYear,OfficialRating,RunTimeTicks,SeriesName,SeasonName,SeriesId,ParentIndexNumber,IndexNumber' });
    if (stale()) return;
    if (!r.ok || !r.data?.Id) return say(r.error || 'The server returned unexpected item data.');
    const it: Item = r.data;
    m.item = it;
    if (m.tracksFor !== m.id) Object.assign(m, { tracksFor: m.id, tracks: tracksOf(it), source: '', audio: undefined, sub: undefined, quality: 0 });
    m.status = '';
    if (['Movie', 'Series'].includes(it.Type ?? '') && !m.more.length) moreLikeThis(it.Id).then((more) => { if (m.id === it.Id) { m.more = more; tiles(); redraw(); } });
    if (it.Type === 'Series') {
      say('Loading seasons...');
      const s = await get(`/Shows/${it.Id}/Seasons`, { fields: 'Overview', isMissing: false });
      if (stale()) return;
      m.seasons = items(s);
      if (!m.seasons.length) return say(s.error);
      if (!m.seasons.some((x) => x.Id === m.season)) m.season = startSeason(m.seasons).Id;
      await episodes(it.Id, m.season, stale);
    } else if (it.Type === 'Season') await episodes(it.SeriesId ?? '', it.Id, stale);
    else if (it.Type === 'BoxSet') {
      say('Loading items...');
      const c = await get('/Items', { parentId: it.Id, recursive: true, includeItemTypes: 'Movie,Series', sortBy: 'SortName', sortOrder: 'Ascending', limit: 100, fields: 'Overview,PrimaryImageAspectRatio' });
      if (stale()) return;
      m.list = items(c); tiles(); say(c.error);
    } else redraw();
  }
  async function episodes(series: string, season: string, stale: () => boolean) {
    say('Loading episodes...');
    const r = await get(`/Shows/${series}/Episodes`, { seasonId: season, isMissing: false, fields: 'Overview,PrimaryImageAspectRatio' });
    if (stale()) return;
    m.list = items(r); tiles(); say(r.error);
  }

  /** The tiles under the buttons: episodes or the films of a collection, and titles like this one. */
  function tiles() {
    const it = m.item, old = m.rows;
    if (!it) return;
    const show = it.Type === 'Series' || it.Type === 'Season', rows: Row[] = [];
    if (m.list.length) rows.push(show ? { title: it.Type === 'Season' ? 'Episodes' : m.seasons.find((x) => x.Id === m.season)?.Name ?? 'Episodes', cards: m.list.map((e) => ({ ...cardOf(e, 240, 135), poster: imageUrl(e.Id, 300), title: `${e.IndexNumber !== undefined ? `${e.IndexNumber}. ` : ''}${e.Name ?? 'Untitled'}`, sub: [runLength(e.RunTimeTicks), resumeSeconds(e) > 5 && `resume ${formatTime(resumeSeconds(e))}`].filter(Boolean).join('  ·  '), progress: e.UserData?.PlayedPercentage, badge: e.UserData?.Played ? 5 : undefined })) }
      : { title: 'In this collection', cards: m.list.map((e) => cardOf(e, 140, 210)) });
    // Only once the page is complete, so the tiles do not move under the cursor.
    if (m.more.length && (it.Type !== 'Series' || m.list.length)) rows.push({ title: 'More Like This', cards: m.more.map((e) => cardOf(e, 140, 210)) });
    m.rows = rows.length ? new RowsState(rows, 14) : undefined;
    if (!m.rows) { m.onRows = false; return; }
    if (old && old.rows[0]?.cards[0]?.id === rows[0].cards[0].id) { // the same tiles with fresh watched marks
      m.rows.key = old.key; m.rows.r = Math.min(old.r, rows.length - 1);
      old.cols.forEach((c, i) => { if (rows[i]) { m.rows!.cols[i] = Math.min(c, rows[i].cards.length - 1); m.rows!.offs[i] = old.offs[i]; } });
    } else if (show && m.list.length) { // start at the episode to watch
      const at = m.list.findIndex((e) => !e.UserData?.Played);
      m.rows.cols[0] = Math.max(0, at); m.rows.show(0);
    }
  }
  const chosen = () => (m.onRows ? [...m.list, ...m.more].find((e) => e.Id === m.rows?.card?.id) : undefined);
  /** The episode the cursor was on last, for the button that opens its own page. */
  const episode = () => (m.item?.Type === 'Series' || m.item?.Type === 'Season' ? m.list[m.rows?.cols[0] ?? 0] : undefined);

  function play(id: string, title: string, startTicks: number) {
    const own = id === m.id && m.tracks ? { sourceId: m.source, audioIndex: m.audio, subtitleIndex: m.sub, quality: m.quality } : {};
    p.go('player', { play: { itemId: id, title, startTicks, from: 'details', ...own } });
  }
  async function nextUp() {
    say('Finding next up episode...');
    const id = m.id, r = await get('/Shows/NextUp', { seriesId: id, limit: 1, fields: 'Overview' });
    if (id !== m.id || !p.active) return;
    const ep = items(r)[0];
    if (!ep) return say(r.error || 'No next up episode is available.');
    m.status = '';
    play(ep.Id, ep.Name ?? '', ep.UserData?.PlaybackPositionTicks ?? 0);
  }
  async function toggle(what: 'FavoriteItems' | 'PlayedItems', on: boolean) {
    const id = m.id, fav = what === 'FavoriteItems';
    say(fav ? 'Updating favorite...' : 'Updating watched status...');
    const r = await api(on ? 'DELETE' : 'POST', `/Users/${loadSession().userId}/${what}/${id}`);
    if (id !== m.id) return;
    if (!r.ok) return say(r.error);
    await load();
    if (id === m.id) say(fav ? 'Favorite updated.' : 'Played updated.');
  }

  // ---- choosing tracks before playback
  const audioNow = () => m.audio ?? m.tracks!.audioIndex, subNow = () => m.sub ?? m.tracks!.subtitleIndex;
  const videoLabel = () => (m.tracks!.sources.length > 1 ? `${m.tracks!.source?.Name || 'Version'}  ·  ` : '') + qualities[m.quality].label;
  function openPicker(kind: Pick) {
    m.pick = kind; m.status = '';
    m.pickAt = Math.max(0, choices().findIndex((c) => c.title.startsWith('●')));
    redraw();
  }
  function closePicker() { m.pick = ''; m.status = ''; redraw(); }
  const picked = (act: () => void) => () => { act(); closePicker(); };

  // ---- subtitles from the internet. Another version of a film is an item of its own on the server.
  const subItem = () => (m.tracks!.sources.length > 1 ? m.tracks!.sourceId : m.id);
  async function findSubs(language = m.language) {
    const seq = ++m.subSeq, left = () => seq !== m.subSeq;
    m.language = language || (say('Searching for subtitles...'), await wantedSubtitleLanguage());
    if (left()) return;
    say(`Searching for ${languageName(m.language)} subtitles...`);
    const r = await api('GET', subtitlePath(subItem(), m.language), undefined, undefined, 60000);
    if (left() || m.pick) return;
    if (!r.ok) return say(subtitleProblem(r));
    m.found = foundSubtitles(r);
    openPicker('found');
    if (m.found.length === 1) say('None found. The server needs a subtitle plugin such as Open Subtitles.');
  }
  async function getSub(id: string) {
    const seq = ++m.subSeq, left = () => seq !== m.subSeq;
    say('Downloading subtitles...');
    const r = await api('POST', subtitlePath(subItem(), id), undefined, undefined, 60000);
    if (left()) return;
    if (!r.ok) return say(subtitleProblem(r));
    say('Adding subtitles...');
    for (let i = 0; i < 10; i++) { // the server lists the new file after a moment
      await new Promise((done) => setTimeout(done, 3000));
      if (left()) return;
      const c = await get(`/Items/${m.id}`, { fields: 'Overview,MediaSources,MediaStreams,Genres,People,Studios' });
      if (left()) return;
      if (!c.ok) continue;
      const now = tracksOf(c.data, m.tracks!.sourceId), added = newSubtitle(m.tracks!.subs, now.subs);
      if (added < 0) continue;
      if (m.audio !== undefined) m.audio = sameTrack(m.tracks!.audio, now.audio, m.audio);
      m.item = c.data; m.tracks = now; m.sub = added;
      return say('Subtitles added and selected.');
    }
    say('Subtitles saved. Open this page again in a minute to see them.');
  }

  function choices(): Line[] {
    const line = (label: string, on: boolean, run: () => void): Line => ({ title: (on ? '● ' : '') + label, run });
    if (m.pick === 'season') return m.seasons.map((s) => line((s.Name ?? 'Season') + (s.UserData?.Played ? '  ·  ✓ Watched' : ''), s.Id === m.season, picked(() => { m.season = s.Id; m.list = []; const seq = ++m.seq; episodes(m.id, s.Id, () => seq !== m.seq); })));
    const t = m.tracks!;
    if (m.pick === 'audio') return t.audio.map((c) => line(c.label, c.index === audioNow(), picked(() => { m.audio = c.index; })));
    if (m.pick === 'subs') return [...t.subs.map((c) => line(c.label, c.index === subNow(), picked(() => { m.sub = c.index; }))), line('Find more online...', false, () => { closePicker(); findSubs(); })];
    if (m.pick === 'found') return m.found.map((f) => line(f.label, false, () => { if (f.id) { closePicker(); getSub(f.id); } else openPicker('language'); }));
    if (m.pick === 'language') return languages.map((g) => line(g.label, g.id === m.language, () => { closePicker(); findSubs(g.id); }));
    return videoChoices(t).map((c) => line(c.label, c.kind === 'source' ? c.id === t.sourceId : c.id === String(m.quality), picked(() => {
      // Stream numbers differ between versions: start from its defaults.
      if (c.kind === 'source') Object.assign(m, { source: c.id, tracks: tracksOf(m.item!, c.id), audio: undefined, sub: undefined });
      else m.quality = Number(c.id);
    })));
  }

  function actions(): Act[] {
    const it = m.item, out: Act[] = [], t = m.tracks;
    if (!it) return out;
    const single = !['Series', 'Season', 'BoxSet'].includes(it.Type ?? ''), at = resumeSeconds(it), name = it.Name ?? '';
    if (it.Type === 'Series') out.push({ id: 'play', icon: 'play', title: 'Play next up', wide: true, run: nextUp });
    if (it.Type === 'Season' && m.list.length) out.push({ id: 'play', icon: 'play', title: 'Play', wide: true, run: () => { const e = m.list.find((x) => !x.UserData?.Played) ?? m.list[0]; play(e.Id, e.Name ?? '', e.UserData?.PlaybackPositionTicks ?? 0); } });
    if (it.Type === 'Series' && m.seasons.length > 1) out.push({ id: 'season', icon: 'list', title: m.seasons.find((s) => s.Id === m.season)?.Name ?? 'Season', wide: true, run: () => openPicker('season') });
    if (single) {
      out.push({ id: 'play', icon: 'play', title: at > 5 ? `Resume ${formatTime(at)}` : 'Play', wide: true, run: () => play(it.Id, name, at > 5 ? it.UserData!.PlaybackPositionTicks! : 0) });
      if (at > 5) out.push({ id: 'again', icon: 'replay', title: 'Play from the beginning', run: () => play(it.Id, name, 0) });
      if (t?.source) {
        if (t.audio.length) out.push({ id: 'audio', icon: 'audio', title: `Audio: ${choiceLabel(t.audio, audioNow())}`, run: () => openPicker('audio') });
        out.push({ id: 'subs', icon: 'subs', title: `Subtitles: ${choiceLabel(t.subs, subNow())}`, run: () => openPicker('subs') }, { id: 'video', icon: 'video', title: `Quality: ${videoLabel()}`, run: () => openPicker('video') });
      }
    }
    const e = episode();
    if (e) out.push({ id: 'episode', icon: 'info', title: `About episode ${e.IndexNumber ?? ''}, audio and subtitles`, run: () => open(e.Id) });
    if (it.SeriesId && it.Type !== 'Series') out.push({ id: 'series', icon: 'series', title: 'Go to series', run: () => open(it.SeriesId!) });
    const fav = !!it.UserData?.IsFavorite, seen = !!it.UserData?.Played;
    out.push({ id: 'fav', icon: fav ? 'fav' : 'nofav', title: fav ? 'Remove from favorites' : 'Add to favorites', run: () => toggle('FavoriteItems', fav) }, { id: 'seen', icon: seen ? 'seen' : 'unseen', title: seen ? 'Mark as unplayed' : 'Mark as played', run: () => toggle('PlayedItems', seen) });
    return out;
  }
  function back() { const last = m.trail.pop(); if (last) show(last); else { m.subSeq++; p.back(); } }

  const acts = actions(), at = Math.max(0, acts.findIndex((a) => a.id === m.act));
  useKeys('details', (k) => {
    if (m.pick) {
      const list = choices();
      if (k === 'up') m.pickAt = Math.max(0, m.pickAt - 1);
      else if (k === 'down') m.pickAt = Math.min(list.length - 1, m.pickAt + 1);
      else if (k === 'ok') { list[m.pickAt]?.run(); return true; }
      else if (k === 'back' || k === 'left') closePicker();
      redraw();
      return true;
    }
    if (k === 'back') { if (m.onRows) { m.onRows = false; redraw(); } else back(); return true; }
    if (m.onRows && m.rows) {
      const it = chosen(), ep = it?.Type === 'Episode' && m.rows.r === 0;
      if (it && (k === 'ok' || k === 'play' || k === 'playpause')) { if (ep) play(it.Id, it.Name ?? '', it.UserData?.PlaybackPositionTicks ?? 0); else open(it.Id); return true; }
      if (it && k === 'options') { open(it.Id); return true; }
      if (!m.rows.press(k)) { if (k !== 'up') return false; m.onRows = false; }
    } else if (k === 'left') m.act = acts[Math.max(0, at - 1)]?.id ?? m.act;
    else if (k === 'right') m.act = acts[Math.min(acts.length - 1, at + 1)]?.id ?? m.act;
    else if (k === 'down') { if (m.rows) { m.onRows = true; m.rows.r = 0; } }
    else if (k === 'ok') { acts[at]?.run(); return true; }
    else if (k === 'play' || k === 'playpause') { acts.find((a) => a.id === 'play')?.run(); return true; }
    else return k === 'up';
    redraw();
    return true;
  });

  // The text belongs to the title of the page, or to the tile under the cursor.
  const l = look(), it = m.item, about = chosen() ?? it, isEpisode = about?.Type === 'Episode', series = isEpisode ? about?.SeriesName ?? '' : '';
  const meta = !about ? '' : [isEpisode && `Season ${about.ParentIndexNumber ?? ''}, Episode ${about.IndexNumber ?? ''}`, about.ProductionYear, about.OfficialRating, runLength(about.RunTimeTicks), about.CommunityRating && `★ ${about.CommunityRating.toFixed(1)}`, about.UserData?.Played && '✓ Watched', ...(about.Genres ?? []).slice(0, 3)].filter(Boolean).join('  ·  ');
  const people = it?.People ?? [], cast = people.filter((x) => x.Type === 'Actor').slice(0, 5).map((x) => x.Name).join(', '), director = people.find((x) => x.Type === 'Director')?.Name;
  const names = [cast && `With ${cast}`, director && `Directed by ${director}`].filter(Boolean).join('    ');
  // Wide buttons carry their words, round ones say them while chosen.
  let x = 44;
  const places = acts.map((a) => { const w = a.wide ? 74 + a.title.length * 11.5 : 52, here = x; x += w + 14; return { x: here, w }; });
  const list = m.pick ? choices() : [], first = Math.max(0, Math.min(m.pickAt - 4, list.length - 10));
  return (
    <>
      <Backdrop />
      {it && <Pic w={1280} h={720} src={imageUrl((it.Type === 'Episode' && it.SeriesId) || it.Id, 720, 'Backdrop')} />}
      <Box w={1280} h={720} c={l.bg} o={0.8} />
      {it && !isEpisode && <Pic x={1020} y={40} w={200} h={300} src={posterUrl(about!)} fit="contain" />}
      {isEpisode && <Pic x={860} y={40} w={360} h={203} src={imageUrl(about!.Id, 500)} fit="contain" />}
      {!!series && <Txt x={44} y={36} w={760} b c={l.accent}>{series}</Txt>}
      <Txt x={44} y={series ? 62 : 40} w={760} s="large" b c={l.head}>{about?.Name ?? (it ? 'Untitled' : '')}</Txt>
      <Txt x={44} y={series ? 106 : 86} w={760} c={l.muted}>{meta}</Txt>
      {about && <Txt x={44} y={series ? 138 : 120} w={760} lines={isEpisode ? 6 : 5} c={l.text}>{about.Overview?.trim() || 'No description available.'}</Txt>}
      {!m.onRows && <Txt x={44} y={258} w={900} s="smallest" c={l.muted}>{names}</Txt>}
      {acts.map((a, i) => <RoundButton key={a.id} x={places[i].x} y={298} icon={a.icon} label={a.title} on={!m.onRows && !m.pick && i === at} wide={a.wide ? places[i].w : 0} />)}
      <Txt x={44} y={384} w={1160} c={l.accent}>{m.status}</Txt>
      {m.rows && <Rows key={m.rows.key} s={m.rows} focused={m.onRows && !m.pick} lookKey={lookKey()} y={404} />}
      {!!m.pick && (
        <Box x={840} w={440} h={720} c="rgba(14,14,18,0.96)">
          <Txt x={30} y={40} w={390} s="large" b c="#FFFFFF">{{ season: 'Season', audio: 'Audio', subs: 'Subtitles', video: 'Quality', found: `Found: ${languageName(m.language)}`, language: 'Language' }[m.pick]}</Txt>
          {list.slice(first, first + 10).map((c, i) => { const on = first + i === m.pickAt; return <Box key={first + i} x={16} y={104 + i * 56} w={408} h={48} r={8} c={on ? '#FFFFFF' : undefined}><Txt x={16} w={376} h={48} b={on} mid c={on ? '#101014' : '#FFFFFF'}>{c.title}</Txt></Box>; })}
          <Txt x={30} y={680} w={390} s="smallest" c="#9A9AA5">OK: choose    Back: close</Txt>
        </Box>
      )}
      {m.onRows && isEpisode && !m.pick && !!moreKey && <Txt x={44} y={258} w={760} s="smallest" c={l.muted}>{`OK: play    ${moreKey}: about this episode, audio and subtitles`}</Txt>}
    </>
  );
}
