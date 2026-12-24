import { api, choiceLabel, foundSubtitles, get, imageUrl, items, languageName, languages, loadSession, newSubtitle, posterUrl, qualities, sameTrack, subtitlePath, subtitleProblem, tracksOf, videoChoices, wantedSubtitleLanguage, type Found, type Tracks } from './api';
import { moreKey } from './platform';
import { moreLikeThis } from './recommend';
import { look } from './theme';
import { Backdrop, Box, Pic, Slide, Txt, useModel } from './ui';
import { formatTime, resumeSeconds, runLength, TICKS, type Item } from './util';
import { useActivate, useKeys, type ViewProps } from './views';

type Line = { kind: 'action' | 'episode' | 'open' | 'choice'; title: string; id?: string; like?: boolean; run?: () => void; item?: Item };
type Pick = '' | 'season' | 'audio' | 'subs' | 'video' | 'found' | 'language';

/** The season with the next episode to watch; specials only when there is nothing else. */
function startSeason(seasons: Item[]) {
  const real = seasons.filter((s) => (s.IndexNumber ?? 1) > 0);
  return real.find((s) => !s.UserData?.Played) ?? real[0] ?? seasons[0];
}

export function DetailsView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ id: '', item: undefined as Item | undefined, seasons: [] as Item[], season: '', list: [] as Item[], more: [] as Item[], trail: [] as string[], status: '', at: 0, first: 0, seq: 0,
    tracks: undefined as Tracks | undefined, tracksFor: '', source: '', audio: undefined as number | undefined, sub: undefined as number | undefined, quality: 0,
    pick: '' as Pick, pickAt: 0, kept: 0, found: [] as Found[], language: '', subSeq: 0 }));
  const say = (t: string) => { m.status = t; redraw(); };

  useActivate(p, () => {
    if (p.payload.returning && m.id) { m.pick = ''; load(); return; } // back from the player: same page, fresh watched state
    m.trail = [];
    show(p.payload.item ?? '');
  });

  function show(id: string) {
    Object.assign(m, { id, item: undefined, seasons: [], season: '', list: [], more: [], at: 0, first: 0, pick: '', status: 'Loading details...', subSeq: m.subSeq + 1 });
    redraw();
    load();
  }
  const open = (id: string) => { m.trail.push(m.id); show(id); };

  async function load() {
    const seq = ++m.seq, stale = () => seq !== m.seq;
    const r = await get(`/Items/${m.id}`, { fields: 'Overview,MediaSources,MediaStreams,Genres,People,Studios,ProductionYear,OfficialRating,RunTimeTicks,SeriesName,SeasonName,SeriesId,ParentIndexNumber,IndexNumber' });
    if (stale()) return;
    if (!r.ok || !r.data?.Id) return say(r.error || 'The server returned unexpected item data.');
    const it: Item = r.data;
    m.item = it;
    if (m.tracksFor !== m.id) Object.assign(m, { tracksFor: m.id, tracks: tracksOf(it), source: '', audio: undefined, sub: undefined, quality: 0 });
    m.status = '';
    if (['Movie', 'Series'].includes(it.Type ?? '') && !m.more.length) moreLikeThis(it.Id).then((more) => { if (m.id === it.Id) { m.more = more; redraw(); } });
    if (it.Type === 'Series') {
      say('Loading seasons...');
      const s = await get(`/Shows/${it.Id}/Seasons`, { fields: 'Overview' });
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
      m.list = items(c); say(c.error);
    } else redraw();
  }
  async function episodes(series: string, season: string, stale: () => boolean) {
    say('Loading episodes...');
    const r = await get(`/Shows/${series}/Episodes`, { seasonId: season, fields: 'Overview,PrimaryImageAspectRatio' });
    if (stale()) return;
    m.list = items(r); say(r.error);
  }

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
    if (!m.pick) m.kept = m.at;
    m.pick = kind; m.first = 0;
    m.at = Math.max(0, lines().findIndex((c) => c.title.startsWith('●')));
    say('Choose, or press Back to keep the current one.');
  }
  function closePicker() { m.pick = ''; m.at = m.kept; m.first = 0; m.status = ''; redraw(); }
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
    const line = (label: string, on: boolean, run: () => void): Line => ({ kind: 'choice', title: (on ? '●  ' : '    ') + label, run });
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

  function lines(): Line[] {
    const it = m.item;
    if (!it) return [];
    if (m.pick) return choices();
    const act = (title: string, run: () => void): Line => ({ kind: 'action', title, run }), out: Line[] = [], t = m.tracks;
    const single = !['Series', 'Season', 'BoxSet'].includes(it.Type ?? ''), at = resumeSeconds(it), name = it.Name ?? '';
    const listed = () => {
      for (const e of m.list) {
        const sec = resumeSeconds(e), n = e.Name ?? 'Untitled';
        out.push({ kind: it.Type === 'BoxSet' ? 'open' : 'episode', title: (e.IndexNumber !== undefined ? `${e.IndexNumber}. ${n}` : n) + (sec > 5 ? `  (resume ${formatTime(sec)})` : ''), item: e, run: () => (it.Type === 'BoxSet' ? open(e.Id) : play(e.Id, n, sec * TICKS)) });
      }
    };
    const toSeries = () => { if (it.SeriesId) out.push(act('Go to series', () => open(it.SeriesId!))); };
    if (it.Type === 'Series') out.push(act('Play Next Up', nextUp));
    if (it.Type === 'Series' && m.seasons.length > 1) out.push(act(`Season:  ${m.seasons.find((s) => s.Id === m.season)?.Name ?? ''}`, () => openPicker('season')));
    if (single) {
      if (at > 5) out.push(act(`Resume from ${formatTime(at)}`, () => play(it.Id, name, it.UserData!.PlaybackPositionTicks!)), act('Play from beginning', () => play(it.Id, name, 0)));
      else out.push(act('Play', () => play(it.Id, name, 0)));
      if (it.Type === 'Episode') toSeries();
      if (t?.source) {
        out.push(act(`Video:  ${videoLabel()}`, () => openPicker('video')));
        if (t.audio.length) out.push(act(`Audio:  ${choiceLabel(t.audio, audioNow())}`, () => openPicker('audio')));
        out.push(act(`Subtitles:  ${choiceLabel(t.subs, subNow())}`, () => openPicker('subs')));
      }
    }
    if (it.Type === 'Season') toSeries();
    const show = it.Type === 'Series' || it.Type === 'Season';
    // Episodes come first on a show's page.
    if (show) listed();
    const fav = !!it.UserData?.IsFavorite, seen = !!it.UserData?.Played;
    out.push(act(fav ? 'Remove from favorites' : 'Add to favorites', () => toggle('FavoriteItems', fav)), act(seen ? 'Mark as unplayed' : 'Mark as played', () => toggle('PlayedItems', seen)), act('Back', back));
    if (!show) listed();
    // Only once the page is complete, so the lines do not move under the cursor.
    if (it.Type !== 'Series' || m.list.length) for (const e of m.more) out.push({ kind: 'open', like: true, title: e.Name ?? 'Untitled', item: e, run: () => open(e.Id) });
    return out;
  }
  function back() { const last = m.trail.pop(); if (last) show(last); else { m.subSeq++; p.back(); } }

  const list = lines(), at = Math.min(m.at, Math.max(0, list.length - 1)), ROWS = 3;
  useKeys('details', (k) => {
    const line = list[at];
    if (k === 'back') { if (m.pick) closePicker(); else back(); return true; }
    if (k === 'up') m.at = Math.max(0, at - 1);
    else if (k === 'down') m.at = Math.min(list.length - 1, at + 1);
    else if (k === 'ok') { line?.run?.(); return true; }
    else if ((k === 'options' || k === 'right') && line?.kind === 'episode') { open(line.item!.Id); return true; }
    else return false;
    redraw();
    return true;
  });
  if (at < m.first) m.first = at;
  if (at >= m.first + ROWS) m.first = at - ROWS + 1;

  const l = look(), it = m.item, episode = it?.Type === 'Episode';
  const meta = !it ? '' : [episode && `Season ${it.ParentIndexNumber ?? ''}, Episode ${it.IndexNumber ?? ''}`, it.ProductionYear, it.OfficialRating, runLength(it.RunTimeTicks), it.CommunityRating && `★ ${it.CommunityRating.toFixed(1)}`].filter(Boolean).join('  ·  ');
  const chips: { g: string; x: number; w: number }[] = [];
  for (const g of it?.Genres ?? []) { const last = chips[chips.length - 1], x = last ? last.x + last.w + 10 : 0, w = g.length * 11 + 30; if (x + w > 780) break; chips.push({ g, x, w }); }
  const people = it?.People ?? [], cast = people.filter((x) => x.Type === 'Actor').slice(0, 6).map((x) => x.Name + (x.Role ? ` (${x.Role})` : '')), directors = people.filter((x) => x.Type === 'Director').slice(0, 2).map((x) => x.Name);
  const about = [cast.length ? `Cast: ${cast.join(', ')}` : '', [directors.length ? `Director: ${directors.join(', ')}` : '', it?.Studios?.length ? `Studio: ${it.Studios[0].Name}` : ''].filter(Boolean).join('    ')].filter(Boolean);
  return (
    <>
      <Backdrop />
      {it && <Pic w={1280} h={720} src={imageUrl(it.Id, 720, 'Backdrop')} />}
      <Box w={1280} h={720} c={l.bg} o={0.87} />
      {it && (episode ? <Pic x={60} y={40} w={350} h={197} src={imageUrl(it.Id, 500)} fit="contain" /> : <Pic x={60} y={40} w={350} h={340} src={posterUrl(it)} fit="contain" />)}
      <Txt x={440} y={40} w={780} s="large" b c={l.head}>{it ? (episode ? `${it.SeriesName}  ·  ` : '') + (it.Name ?? 'Untitled') : ''}</Txt>
      <Txt x={440} y={100} w={780} b c={l.muted}>{meta}</Txt>
      {chips.map((c) => <Box key={c.g} x={440 + c.x} y={136} w={c.w} h={30} c={l.card}><Txt w={c.w} h={30} s="smallest" mid align="center" c={l.text}>{c.g}</Txt></Box>)}
      {it && <Txt x={440} y={176} w={780} lines={4} c={l.text}>{it.Overview?.trim() || 'No description available.'}</Txt>}
      {about.map((t, i) => <Txt key={i} x={440} y={288 + i * 24} w={780} s="smallest" c={l.muted}>{t}</Txt>)}
      <Txt x={440} y={352} w={780} c={l.accent}>{m.status}</Txt>
      <Box x={60} y={394} w={1160} h={288} clip>
        <Slide key={m.id + m.pick} y={-m.first * 96}>
          {list.map((line, i) => i < m.first - 2 || i > m.first + ROWS + 1 ? null : (
            <Box key={i} y={i * 96} w={1160} h={90} r={6} c={i === at ? l.accent : undefined}>
              {line.item ? <>
                <Box x={10} y={4} w={146} h={82} c={l.card} /><Pic x={10} y={4} w={146} h={82} src={imageUrl(line.item.Id, 300)} />
                <Txt x={172} y={4} w={970} b c={i === at ? l.on : l.text}>{line.title}</Txt>
                <Txt x={172} y={32} w={970} s="smallest" c={i === at ? l.on : l.muted}>{[line.like && 'More like this', line.like && line.item.ProductionYear, runLength(line.item.RunTimeTicks), line.item.UserData?.Played && '✓ Watched'].filter(Boolean).join('  ·  ')}</Txt>
                <Txt x={172} y={58} w={970} s="smallest" c={i === at ? l.on : l.text}>{line.item.Overview ?? ''}</Txt>
              </> : <Txt x={20} y={30} w={1120} b c={i === at ? l.on : l.text}>{line.title}</Txt>}
            </Box>
          ))}
        </Slide>
      </Box>
      {(it?.Type === 'Series' || it?.Type === 'Season') && <Txt x={60} y={688} w={1160} s="smallest" c={l.muted}>{`OK: play    ${moreKey}: episode details, audio and subtitles    Back: return`}</Txt>}
    </>
  );
}
