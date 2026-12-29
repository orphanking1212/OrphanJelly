import { addSeek, seekSum, SKIP, type Seek } from './seek';
import { Video, canPlayFile, canStreamHevc, segmentContainer } from './Video';
import type { IconName } from './icons';
import { stopped } from './watch';
import { api, choiceLabel, foundSubtitles, get, hasChoice, items, languageName, languages, lineSpeed, loadSession, makeUrl, newSubtitle, qualities, sameTrack, streamLabel, streamUrl, subtitlePath, subtitleProblem, tracksOf, videoChoices, wantedSubtitleLanguage, type Found, type Tracks } from './api';
import fadeBottom from './images/fade_bottom.png';
import fadeTop from './images/fade_top.png';
import { group, player, syncSend } from './live';
import { look } from './theme';
import { Box, Fade, Pic, RoundButton, Txt, useModel } from './ui';
import { clock, deviceId, formatTime, itemSubtitle, neighbours, randomHex, reallyEnded, TICKS, type Item } from './util';
import type { VideoHandle, VideoState } from './videoTypes';
import { useActivate, useKeys, type ViewProps } from './views';
import { useEffect } from 'react';
import { AppState } from 'react-native';

type Menu = '' | 'audio' | 'subs' | 'video' | 'found' | 'language' | 'info';
type Row = { label: string; on: boolean; run(): void };
type Area = 'bar' | 'buttons' | 'skip';
/** Kept from one video to the next: the picked quality, how far automatic went down, and whether HEVC streams failed here. */
const line = { picked: 0, step: 0, noHevc: false };
const calm = { wait: 150 };
const fresh = () => ({
  id: '', item: undefined as Item | undefined, tracks: undefined as Tracks | undefined, source: '', audio: -1, sub: -1, quality: 0, session: '',
  title: '', line: '', url: '', kind: 'hls' as 'hls' | 'file', start: 0, state: 'buffering' as VideoState, direct: false, noDirect: false,
  prev: undefined as Item | undefined, next: undefined as Item | undefined, done: [] as string[], stalls: [] as number[], quiet: 0, clear: 0, broke: -99, sending: Promise.resolve() as Promise<unknown>,
  attempt: 0, good: 0, stall: 0, last: 0, failed: false, reported: false, wasPaused: false, sinceReport: 0,
  message: '', toast: '', toastLeft: 0, shown: false, area: 'bar' as Area, button: 'play', menu: '' as Menu, menuAt: 0,
  segments: [] as { kind: string; from: number; to: number }[], skip: -1, skipOver: false, queue: [] as { id: string; type: string }[],
  seek: undefined as Seek | undefined, landed: undefined as { t: number; at: number } | undefined,
  found: [] as Found[], language: '', subSeq: 0, stopping: false, wanted: {} as { sourceId?: string; audioIndex?: number; subtitleIndex?: number },
});

export function PlayerView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ ...fresh(), token: 0, hide: undefined as ReturnType<typeof setTimeout> | undefined, skipTimer: undefined as ReturnType<typeof setTimeout> | undefined, seekTimer: undefined as ReturnType<typeof setTimeout> | undefined, video: { current: null as VideoHandle | null }, peerSeek: 0 }));
  const video = m.video;

  useActivate(p, () => {
    if (m.reported) report('stopped');
    clearTimeout(m.hide); clearTimeout(m.skipTimer); clearSeek();
    const play = p.payload.play ?? {};
    Object.assign(m, fresh(), { token: m.token + 1, peerSeek: 0, title: play.title || 'Video', quality: play.quality || line.picked, message: 'Loading...', queue: [...(play.queue ?? [])], wanted: { sourceId: play.sourceId, audioIndex: play.audioIndex, subtitleIndex: play.subtitleIndex } });
    showControls();
    if (play.itemId) fetchItem(play.itemId, play.startTicks ?? 0); else playQueued();
  });

  /** An answer that arrives after another video was chosen, or after leaving, is dropped. */
  const guard = () => { const t = m.token; return () => t !== m.token || m.stopping; };

  // ---- starting
  async function fetchItem(id: string, startTicks: number) {
    m.id = id; m.subSeq++; m.token++; // answers meant for the video before are dropped
    Object.assign(m, { prev: undefined, next: undefined });
    const left = guard();
    const r = await get(`/Items/${id}`, { fields: 'Overview,MediaSources,MediaStreams,SeriesName,SeasonName,SeriesId,ParentIndexNumber,IndexNumber,UserData,RunTimeTicks' });
    if (left()) return;
    if (!r.ok || !r.data) return fail(`Could not start playback: ${r.error}`);
    m.item = r.data as Item;
    heading(m.item);
    useTracks(m.wanted);
    m.wanted = {}; m.noDirect = false; m.segments = []; m.skip = -1;
    playFrom(startTicks / TICKS);
    showControls();
    findNeighbours(m.item, left);
    const s = await api('GET', `/MediaSegments/${id}`);
    if (!left() && m.id === id) m.segments = items(s).filter((x) => ['Intro', 'Outro', 'Recap'].includes(x.Type ?? '')).map((x: any) => ({ kind: x.Type, from: x.StartTicks / TICKS, to: x.EndTicks / TICKS }));
  }

  async function findNeighbours(it: Item, left: () => boolean) {
    if (it.Type !== 'Episode' || !it.SeriesId) return;
    const r = await get(`/Shows/${it.SeriesId}/Episodes`, { fields: 'Overview', isMissing: false });
    if (left() || !r.ok) return;
    Object.assign(m, neighbours(items(r), it.Id));
    redraw();
  }

  /** Tracks of a version: the wanted ones when they exist in it, otherwise the server's defaults. */
  function useTracks(w: typeof m.wanted) {
    const t = (m.tracks = tracksOf(m.item!, w.sourceId));
    m.source = t.sourceId;
    m.audio = hasChoice(t.audio, w.audioIndex) ? w.audioIndex! : t.audioIndex;
    m.sub = hasChoice(t.subs, w.subtitleIndex) ? w.subtitleIndex! : t.subtitleIndex;
  }

  /** Big line: film or series. Small line: episode, or year, rating and length. */
  function heading(it: Item) {
    const mins = Math.floor((it.RunTimeTicks ?? 0) / 600000000), ep = it.Type === 'Episode' && it.SeriesName;
    m.title = (ep ? it.SeriesName : it.Name) ?? m.title;
    m.line = [...(ep ? [itemSubtitle(it), it.Name] : [it.ProductionYear, it.OfficialRating]), mins ? `${mins} min` : ''].filter(Boolean).join('  ·  ');
  }

  /** The original file when this TV can play it as it is, otherwise a stream converted by the server. */
  function fileUrl() {
    const src = m.tracks?.source;
    if (!src || m.sub >= 0 || level() || m.noDirect) return '';
    const names = (src.Container ?? '').toLowerCase().split(','), box = names.includes('mp4') ? 'mp4' : names.includes('mkv') ? 'mkv' : '';
    const v = src.MediaStreams?.find((s) => s.Type === 'Video'), a = src.MediaStreams?.find((s) => s.Type === 'Audio');
    // The file plays its first sound track. Any other needs the server.
    if (!box || !v || (a && a.Index !== m.audio) || !canPlayFile(box, (v.Codec ?? '').toLowerCase(), (v.BitDepth ?? 8) > 8, (a?.Codec ?? 'aac').toLowerCase())) return '';
    const s = loadSession();
    return makeUrl(s.server, `/Videos/${m.id}/stream.${box}`, { static: true, MediaSourceId: m.source, PlaySessionId: m.session, ApiKey: s.token });
  }

  /** What is really asked for: the picked quality, or the step automatic is on. */
  const level = () => m.quality || line.step;
  function playFrom(seconds: number) {
    clearSeek(); m.landed = undefined;
    stopEncoding();
    m.session = randomHex(16);
    const file = fileUrl();
    Object.assign(m, { direct: !!file, kind: file ? 'file' : 'hls', url: file || streamUrl(m.id, m.tracks?.source, m.source, m.session, m.audio, m.sub, level(), segmentContainer, !line.noHevc && canStreamHevc()), start: seconds, last: seconds, state: 'buffering', stall: 0, failed: false, reported: false, stalls: [], clear: 0, quiet: Date.now() + 12000 });
    if (!m.attempt) m.message = 'Loading...';
    redraw();
  }
  function stopEncoding() { if (m.session && !m.direct) api('DELETE', '/Videos/ActiveEncodings', { deviceId: deviceId(), playSessionId: m.session }); }

  // ---- what the video tells us
  function onState(s: VideoState, why = '') {
    if (m.stopping || m.failed) return;
    if (s === 'finished') {
      const at = Math.max(video.current?.position() ?? 0, m.last), end = duration();
      if (!reallyEnded(at, end) && Math.abs(at - m.broke) > 10) { m.broke = at; m.last = at; console.warn(`stopped at ${at} of ${end}`); m.message = 'Loading...'; playFrom(at); return; }
    }
    // Automatic: two stops within a minute, or one long one, are too many. Waiting after a jump is normal.
    if (s === 'buffering' && m.state === 'playing' && Date.now() > m.quiet) { m.clear = 0; m.stalls = [...m.stalls.filter((t) => Date.now() - t < 60000), Date.now()]; if (m.stalls.length > 1 && stepDown()) return; }
    m.state = s;
    if (group.on && (s === 'playing' || s === 'buffering')) reportSync(s === 'playing');
    if (s === 'playing') {
      m.message = '';
      if (!m.reported) { m.reported = true; report('playing'); }
      if (m.wasPaused) { m.wasPaused = false; report('progress'); }
    } else if (s === 'paused') { m.wasPaused = true; report('progress'); showControls(); }
    else if (s === 'finished') finished();
    else if (s === 'error') recover(why || 'the video could not be played');
    redraw();
  }

  function stepDown() {
    if (m.quality || line.step >= qualities.length - 1) return false;
    const file = m.tracks?.source?.Bitrate ?? 99e6;
    do line.step++; while (line.step < qualities.length - 1 && qualities[line.step].bitrate > file * 0.8); // a step that is not less helps nobody
    calm.wait = Math.min(1200, calm.wait * 2);
    playFrom(position());
    return true;
  }
  /** After a calm while there may be room again; asked before trying. */
  async function stepUp() {
    if (m.quality || !line.step || group.on) return;
    const left = guard(), session = m.session, speed = await lineSpeed(), file = m.tracks?.source?.Bitrate || 20000000;
    const up = qualities[line.step - 1].bitrate >= file ? 0 : line.step - 1, need = qualities[up].bitrate || file;
    if (left() || session !== m.session || m.state !== 'playing' || speed < need * 1.6) return;
    line.step = up;
    playFrom(position());
  }

  /** Carries on from the same place with the next lower quality, and gives up after four tries. A picked quality stays. */
  function recover(reason: string) {
    if (m.stopping || m.failed) return;
    console.warn(`playback trouble ${m.attempt + 1}: ${reason}`);
    if (++m.attempt > 4) return fail(`Playback failed: ${reason}`);
    if (m.direct) m.noDirect = true; // the file itself did not work here: let the server convert it first
    else if (!line.noHevc && /hevc/.test(m.url)) line.noHevc = true;
    else if (!m.quality && line.step < qualities.length - 1) line.step++;
    m.message = 'That stream had a problem. Trying again...';
    playFrom(m.last);
  }
  function fail(reason: string) {
    if (m.reported) report('stopped');
    stopEncoding();
    Object.assign(m, { failed: true, reported: false, url: '', menu: '', shown: false, message: `${reason}\nOK: try again    Back: exit` });
    redraw();
  }
  function retry() { Object.assign(m, { failed: false, attempt: 0, noDirect: false }); if (m.item) playFrom(m.last); else fetchItem(m.id, 0); }

  async function finished() {
    m.skip = -1; if (m.reported) report('stopped'); m.reported = false;
    m.token++; // a second end of the same video must not skip an episode
    m.done.push(m.id);
    if (m.queue.length) { m.attempt = 0; return playQueued(); }
    if (m.item?.Type === 'Episode' && m.item.SeriesId) {
      m.message = 'Finding next episode...'; redraw();
      const left = guard();
      if (!m.next) await findNeighbours(m.item, left);
      if (left()) return;
      const next = m.next;
      if (next) { m.attempt = 0; m.message = 'Loading...'; return fetchItem(next.Id, 0); }
    }
    m.message = 'Finished. Press Back to return.'; redraw();
  }
  /** A show in the queue becomes its episodes, from the first unwatched one. */
  async function playQueued() {
    const e = m.queue.shift();
    if (!e) { m.message = 'Nothing to play here. Press Back to return.'; return redraw(); }
    if (e.type !== 'Series') return fetchItem(e.id, 0);
    const left = guard(), list = items(await get(`/Shows/${e.id}/Episodes`, { isMissing: false }));
    if (left()) return;
    m.queue = [...list.slice(Math.max(0, list.findIndex((x) => !x.UserData?.Played))).map((x) => ({ id: x.Id, type: 'Episode' })), ...m.queue];
    playQueued();
  }

  const duration = () => video.current?.duration() || (m.item?.RunTimeTicks ?? 0) / TICKS;
  /** Until the picture moves, the place is where it is about to start. */
  const position = () => (m.state === 'finished' ? duration() : video.current?.position() || m.last);

  function report(kind: 'playing' | 'progress' | 'stopped') {
    const path = { playing: '', progress: '/Progress', stopped: '' }[kind], body = { ItemId: m.id, MediaSourceId: m.source, PlaySessionId: m.session, PositionTicks: Math.floor(position() * TICKS), IsPaused: kind === 'progress' && m.state === 'paused', PlayMethod: m.direct ? 'DirectPlay' : 'Transcode', CanSeek: true, AudioStreamIndex: m.audio >= 0 ? m.audio : undefined, SubtitleStreamIndex: m.sub >= 0 ? m.sub : undefined };
    if (kind === 'stopped') stopped(m.id, body, m.item?.RunTimeTicks ?? 0, m.sending);
    else m.sending = api('POST', `/Sessions/Playing${path}`, undefined, body);
  }

  // ---- every second
  function tick() {
    if (m.stopping) return;
    if (m.toastLeft > 0 && --m.toastLeft === 0) m.toast = '';
    if (m.state === 'playing') {
      m.stall = 0;
      if (position() > 0) m.last = position();
      if (++m.clear >= calm.wait) { m.clear = 0; stepUp(); }
      if (++m.good >= 60) m.attempt = 0; // a minute of normal playback earns a fresh set of retries
      if (++m.sinceReport >= 10) { m.sinceReport = 0; report('progress'); }
    } else if (m.state === 'buffering' && m.url) { m.good = 0; if (++m.stall >= 45) { m.stall = 0; recover('the stream stopped arriving'); } }
    updateSkip();
    redraw();
  }
  useEffect(() => { if (!p.active) return; const t = setInterval(tick, 1000); return () => clearInterval(t); }, [p.active, p.payload.id]);

  // Leaving the app may be the last chance to say where one was.
  useEffect(() => { if (!p.active) return; const s = AppState.addEventListener('change', (now) => { if (now !== 'active' && m.reported && !m.stopping) report('progress'); }); return () => s.remove(); }, [p.active]);

  function updateSkip() {
    if (m.state !== 'playing' && m.state !== 'paused') return;
    const at = position(), found = m.segments.findIndex((s) => at >= s.from && at < s.to - 2);
    if (found === m.skip) return;
    clearTimeout(m.skipTimer);
    m.skip = found; m.skipOver = false;
    if (found < 0) { if (m.area === 'skip') m.area = 'bar'; }
    else m.skipTimer = setTimeout(() => { m.skipOver = true; redraw(); }, 8000);
  }
  // After fading it comes back only while the controls are open.
  const canSkip = () => m.skip >= 0 && (m.shown || !m.skipOver);
  function doSkip() { const to = m.segments[m.skip].to; m.skip = -1; m.area = 'bar'; seekTo(to); }

  // ---- controls
  function showControls() {
    if (!m.shown) { m.area = 'bar'; m.button = 'play'; }
    m.shown = true;
    clearTimeout(m.hide);
    m.hide = setTimeout(() => { if (m.state !== 'paused' && !m.menu) { hideControls(); redraw(); } }, 5000);
    redraw();
  }
  function hideControls() { m.shown = false; m.area = 'bar'; clearTimeout(m.hide); }
  const toast = (t: string) => { m.toast = t; m.toastLeft = 3; showControls(); };

  function togglePause() {
    const paused = m.state === 'paused';
    showControls();
    if (group.on) { syncSend(paused ? 'Unpause' : 'Pause', {}); return; }
    if (paused) video.current?.play(); else video.current?.pause();
  }
  function seekTo(target: number, fromGroup = false) {
    const end = duration(), t = Math.max(0, end > 0 ? Math.min(target, end - 1) : target);
    clearSeek();
    showControls();
    if (group.on && !fromGroup) { syncSend('Seek', { PositionTicks: Math.floor(t) * TICKS }); return; }
    m.last = t; m.quiet = Date.now() + 8000;
    m.landed = { t, at: Date.now() };
    video.current?.seek(t);
    if (m.reported) setTimeout(() => { if (m.reported && !m.stopping) report('progress'); }, 1500);
  }
  /** The video needs a moment to arrive; until then it is where it jumped to. */
  const place = () => { const now = position(), l = m.landed; return l && Date.now() - l.at < 4000 && Math.abs(now - l.t) > 6 ? l.t : now; };
  function clearSeek() { clearTimeout(m.seekTimer); m.seek = undefined; }
  /** Presses add up on screen and become one jump. */
  function jump(dir: number, bar = false) {
    m.seek = addSeek(m.seek, dir, bar, place(), duration());
    clearTimeout(m.seekTimer);
    m.seekTimer = setTimeout(commitSeek, m.seek.bar ? 2000 : 600);
    showControls();
  }
  function commitSeek() {
    const s = m.seek;
    if (!s || s.sent) return;
    seekTo(s.to);
    m.seek = { ...s, sent: true };
    m.seekTimer = setTimeout(() => { m.seek = undefined; redraw(); }, 800);
    redraw();
  }

  function leave() {
    if (m.stopping) return;
    m.last = position();
    if (m.reported) report('stopped');
    stopEncoding();
    clearTimeout(m.hide); clearTimeout(m.skipTimer); clearSeek();
    Object.assign(m, { stopping: true, reported: false, url: '', shown: false, menu: '', message: '', toast: '', subSeq: m.subSeq + 1 });
    redraw();
    p.back();
  }

  // ---- phone and SyncPlay
  const reportSync = (ready: boolean) => { if (group.entry) syncSend(ready ? 'Ready' : 'Buffering', { When: new Date().toISOString(), PositionTicks: Math.floor(position()) * TICKS, IsPlaying: true, PlaylistItemId: group.entry }); };
  if (p.active) {
    player.command = (name, sec) => {
      if (name === 'Stop') leave();
      else if (name === 'Seek') seekTo(sec);
      else if (name === 'NextTrack') next();
      else if (name === 'PreviousTrack') previous();
      else if (name === 'PlayPause' || (name === 'Pause' && m.state !== 'paused') || (name === 'Unpause' && m.state === 'paused')) togglePause();
    };
    player.sync = (name, sec) => {
      if (name === 'Stop') return leave();
      if (name === 'Seek' || Math.abs(position() - sec) > 2) seekTo(sec, true);
      if (name === 'Unpause') video.current?.play();
      else { video.current?.pause(); if (name === 'Seek') reportSync(true); }
    };
  }
  function next() { m.last = position(); hideControls(); if (m.reported) report('stopped'); m.reported = false; stopEncoding(); m.url = ''; m.message = 'Loading...'; finished(); }
  const before = () => m.done[m.done.length - 1] ?? m.prev?.Id;
  function previous() {
    const id = before();
    if (!id) return seekTo(0);
    if (m.done.length) { m.done.pop(); m.queue.unshift({ id: m.id, type: m.item?.Type ?? '' }); }
    m.last = position(); if (m.reported) report('stopped');
    m.reported = false; stopEncoding(); m.url = ''; m.attempt = 0; m.message = 'Loading...';
    hideControls(); fetchItem(id, 0);
  }

  const buttons = () => {
    const b: { id: string; icon: IconName; label: string }[] = [];
    if (!group.on && before()) b.push({ id: 'prev', icon: 'prev', label: 'Previous episode' });
    b.push({ id: 'restart', icon: 'replay', label: 'From the beginning' }, { id: 'back', icon: 'back', label: `Back ${SKIP} s` }, m.state === 'paused' ? { id: 'play', icon: 'play', label: 'Play' } : { id: 'play', icon: 'pause', label: 'Pause' }, { id: 'fwd', icon: 'fwd', label: `Forward ${SKIP} s` });
    if (m.queue.length || (!group.on && m.next)) b.push({ id: 'next', icon: 'next', label: 'Next episode' });
    if (m.tracks?.audio.length) b.push({ id: 'audio', icon: 'audio', label: 'Audio' });
    if (m.tracks) b.push({ id: 'subs', icon: 'subs', label: 'Subtitles' }, { id: 'video', icon: 'video', label: 'Quality' });
    return [...b, { id: 'info', icon: 'info' as IconName, label: 'Info' }];
  };
  const pressButton: { [id: string]: () => void } = { prev: previous, restart: () => seekTo(0), back: () => jump(-1), play: togglePause, fwd: () => jump(1), next };

  // ---- side panel: audio, subtitles, video and info
  function openMenu(kind: Menu) { clearTimeout(m.hide); m.menu = kind; m.menuAt = Math.max(0, menuRows().findIndex((r) => r.on)); redraw(); }
  function closeMenu() { m.menu = ''; showControls(); }
  const change = (label: string, act: () => void) => () => { act(); m.menu = ''; m.attempt = 0; playFrom(position()); toast(label); };
  function menuRows(): Row[] {
    const t = m.tracks!;
    if (m.menu === 'audio') return t.audio.map((c) => ({ label: c.label, on: c.index === m.audio, run: change(c.label, () => { m.audio = c.index; }) }));
    if (m.menu === 'subs') return [...t.subs.map((c) => ({ label: c.label, on: c.index === m.sub, run: change(c.label, () => { m.sub = c.index; }) })), { label: 'Find more online...', on: false, run: () => { closeMenu(); findSubs(); } }];
    if (m.menu === 'video') return videoChoices(t).map((c) => ({ label: c.label, on: c.kind === 'source' ? c.id === m.source : c.id === String(m.quality), run: change(c.label, () => { if (c.kind === 'source') useTracks({ sourceId: c.id }); else { m.quality = line.picked = Number(c.id); line.step = 0; calm.wait = 150; } }) }));
    if (m.menu === 'found') return m.found.map((f) => ({ label: f.label, on: false, run: () => { if (f.id) { closeMenu(); getSub(f.id); } else openMenu('language'); } }));
    if (m.menu === 'language') return languages.map((g) => ({ label: g.label, on: g.id === m.language, run: () => { closeMenu(); findSubs(g.id); } }));
    return [];
  }

  // ---- subtitles from the internet. The video keeps playing meanwhile.
  const subItem = () => (m.tracks && m.tracks.sources.length > 1 ? m.source : m.id);
  async function findSubs(language = m.language) {
    const left = guard(), seq = ++m.subSeq, old = () => left() || seq !== m.subSeq;
    if (!language) toast('Searching for subtitles...');
    m.language = language || (await wantedSubtitleLanguage());
    if (old()) return;
    toast(`Searching for ${languageName(m.language)} subtitles...`);
    const r = await api('GET', subtitlePath(subItem(), m.language), undefined, undefined, 60000);
    if (old() || m.failed) return;
    if (!r.ok) return toast(subtitleProblem(r));
    m.found = foundSubtitles(r);
    if (m.found.length === 1) toast('None found. The server needs a subtitle plugin such as Open Subtitles.');
    showControls();
    openMenu('found');
  }
  async function getSub(id: string) {
    const left = guard(), seq = ++m.subSeq, old = () => left() || seq !== m.subSeq;
    toast('Downloading subtitles...');
    const r = await api('POST', subtitlePath(subItem(), id), undefined, undefined, 60000);
    if (old()) return;
    if (!r.ok) return toast(subtitleProblem(r));
    toast('Adding subtitles...');
    for (let i = 0; i < 10; i++) { // the server lists the new file after a moment
      await new Promise((done) => setTimeout(done, 3000));
      if (old()) return;
      const c = await get(`/Items/${m.id}`, { fields: 'Overview,MediaSources,MediaStreams' });
      if (old() || m.failed) return;
      if (!c.ok) continue;
      const now = tracksOf(c.data, m.source), added = newSubtitle(m.tracks!.subs, now.subs);
      if (added < 0) continue;
      m.audio = sameTrack(m.tracks!.audio, now.audio, m.audio);
      m.item = c.data; m.tracks = now; m.sub = added; m.menu = ''; m.attempt = 0;
      playFrom(position());
      return toast(choiceLabel(now.subs, added));
    }
    toast('Subtitles saved. They will be here the next time you play this.');
  }

  useKeys('player', (k) => {
    if (m.stopping) return true;
    if (k === 'back') {
      if (m.menu) closeMenu();
      else if (m.seek && !m.seek.sent) { clearSeek(); showControls(); }
      else if (m.shown && m.state === 'playing') { hideControls(); redraw(); }
      else leave();
      return true;
    }
    if (k === 'stop') { leave(); return true; }
    if (m.failed) { if (k === 'ok' || k === 'play' || k === 'playpause') retry(); return true; }
    if (m.menu === 'info') { if (k === 'ok' || k === 'left' || k === 'options') closeMenu(); return true; }
    if (m.menu) {
      const rows = menuRows();
      if (k === 'up') m.menuAt = Math.max(0, m.menuAt - 1);
      else if (k === 'down') m.menuAt = Math.min(rows.length - 1, m.menuAt + 1);
      else if (k === 'ok') rows[m.menuAt]?.run();
      else if (k === 'left') closeMenu();
      redraw();
      return true;
    }
    if (k === 'playpause') { togglePause(); return true; }
    if (k === 'play') { if (m.state === 'paused') togglePause(); return true; }
    if (k === 'pause') { if (m.state !== 'paused') togglePause(); return true; }
    if (k === 'rewind') { jump(-1); return true; }
    if (k === 'forward') { jump(1); return true; }
    if (!m.shown) {
      if (k === 'ok') { if (canSkip()) doSkip(); else togglePause(); }
      else if (k === 'left') jump(-1);
      else if (k === 'right') jump(1);
      else if (k === 'up' || k === 'down' || k === 'options') { showControls(); m.area = k === 'up' ? 'bar' : 'buttons'; redraw(); }
      else return false;
      return true;
    }
    if (k === 'options') { hideControls(); redraw(); return true; }
    const row = buttons(), at = Math.max(0, row.findIndex((b) => b.id === m.button));
    if (k === 'up') { if (m.area === 'buttons') m.area = 'bar'; else if (canSkip()) m.area = 'skip'; }
    else if (k === 'down') m.area = m.area === 'skip' ? 'bar' : 'buttons';
    else if (k === 'left' || k === 'right') {
      const by = k === 'left' ? -1 : 1;
      if (m.area === 'buttons') m.button = row[Math.min(row.length - 1, Math.max(0, at + by))].id;
      else if (m.area === 'bar') jump(by, true);
    } else if (k === 'ok') {
      if (m.area === 'skip') doSkip();
      else if (m.area === 'bar') { if (m.seek && !m.seek.sent) commitSeek(); else togglePause(); }
      else if (pressButton[row[at].id]) { pressButton[row[at].id](); if (row[at].id === 'next' || row[at].id === 'prev') return true; }
      else { openMenu(row[at].id as Menu); return true; }
    } else return false;
    showControls();
    return true;
  });

  if (!p.active) return null;
  const accent = look().accent, pos = m.seek ? m.seek.to : place(), end = duration(), ratio = end > 0 ? Math.min(1, pos / end) : 0, row = buttons(), knob = m.area === 'bar' ? 22 : 14, thick = m.area === 'bar' ? 8 : 5;
  // Playing on the left, choices on the right.
  const right = row.filter((b) => ['audio', 'subs', 'video', 'info'].includes(b.id)), left = row.filter((b) => !right.includes(b));
  const spot = (b: (typeof row)[number]) => (left.includes(b) ? 60 + left.indexOf(b) * 66 : 1220 - (right.length - right.indexOf(b)) * 66 + 14);
  const white = '#FFFFFF', dim = '#D8E0F2', grey = '#8FA0C4', dark = '#101828', cardColor = 'rgba(60,66,86,0.85)';
  const Button = (x: number, y: number, w: number, h: number, text: string, on: boolean) => <Box key={`${text}${y}`} x={x} y={y} w={w} h={h} r={8} c={on ? white : undefined}><Txt x={16} w={w - 32} h={h} b={on} mid c={on ? dark : white}>{text}</Txt></Box>;
  const skipLit = !m.shown || m.area === 'skip';
  return (
    <>
      {m.url ? <Box w={1280} h={720} c="#000"><Video key={m.url} url={m.url} kind={m.kind} start={m.start} onState={onState} handle={video} /></Box> : <Box w={1280} h={720} c="#000" />}
      {m.shown && (
        <>
          <Pic w={1280} h={130} src={fadeTop} fit="stretch" />
          <Pic y={360} w={1280} h={360} src={fadeBottom} fit="stretch" />
          <Txt x={920} y={28} w={300} s="medium" b align="right" c={white}>{clock(0)}</Txt>
          <Txt x={60} y={462} w={900} s="large" b c={white}>{m.title}</Txt>
          <Txt x={60} y={506} w={900} c={dim}>{m.line}</Txt>
          <Txt x={920} y={508} w={300} align="right" c={dim}>{m.state === 'paused' ? 'Paused' : m.state === 'buffering' ? 'Loading...' : end > 0 ? `Ends at ${clock(end - pos)}` : ''}</Txt>
          <Txt x={60} y={556} w={100} b c={white}>{formatTime(pos)}</Txt>
          <Box x={160} y={569 - thick / 2} w={960} h={thick} r={thick / 2} c="rgba(255,255,255,0.31)" />
          <Box x={160} y={569 - thick / 2} w={960 * ratio} h={thick} r={thick / 2} c={accent} />
          <Box x={160 + 960 * ratio - knob / 2} y={569 - knob / 2} w={knob} h={knob} r={knob / 2} c={white} />
          <Txt x={1130} y={556} w={90} b align="right" c={white}>{end > 0 ? `-${formatTime(end - pos)}` : ''}</Txt>
          {m.seek && <Box x={Math.min(960, Math.max(40, 160 + 960 * ratio - 140))} y={490} w={280} h={52} r={26} c="rgba(11,16,32,0.94)"><Txt w={280} h={52} s="medium" b mid align="center" c={white}>{m.seek.bar ? `${formatTime(m.seek.to)}   (${seekSum(m.seek)})` : `${seekSum(m.seek)}   ${formatTime(m.seek.to)}`}</Txt></Box>}
          {m.seek && m.seek.bar && !m.seek.sent && <Txt x={160} y={584} w={960} s="smallest" align="center" c={dim}>OK: play from here    Back: cancel</Txt>}
          {row.map((b) => <RoundButton key={b.id} x={spot(b)} y={610} icon={b.icon} label={b.label} on={m.area === 'buttons' && b.id === m.button} />)}
        </>
      )}
      {!!m.toast && <Txt x={60} y={60} w={840} s="medium" b c={accent}>{m.toast}</Txt>}
      {!!m.message && <Txt x={40} y={326} w={1200} lines={4} s="medium" b align="center" c={white}>{m.message}</Txt>}
      {m.skip >= 0 && <Fade out={m.skipOver && !m.shown}><Box x={1040} y={m.shown ? 430 : 620} w={180} h={48} r={24} c={skipLit ? white : cardColor}><Txt w={180} h={48} b mid align="center" c={skipLit ? dark : white}>{`Skip ${m.segments[m.skip]?.kind}`}</Txt></Box></Fade>}
      {!!m.menu && <Box x={840} w={390} h={720} c="rgba(14,14,18,0.94)">{m.menu === 'info' ? info() : menu()}</Box>}
    </>
  );

  function menu() {
    const rows = menuRows(), first = Math.max(0, Math.min(m.menuAt - 4, rows.length - 9));
    return (
      <>
        <Txt x={30} y={40} w={390} s="large" b c={white}>{{ audio: 'Audio', subs: 'Subtitles', video: 'Quality', found: `Found: ${languageName(m.language)}`, language: 'Language' }[m.menu as 'audio']}</Txt>
        {rows.slice(first, first + 9).map((r, i) => Button(16, 110 + i * 58, 408, 50, (r.on ? '● ' : '') + r.label, first + i === m.menuAt))}
        <Txt x={30} y={672} w={390} c={grey}>OK: choose    Back: close</Txt>
      </>
    );
  }
  function info() {
    const src = m.tracks?.source, v = src?.MediaStreams?.find((s) => s.Type === 'Video'), rate = src?.Bitrate ? `  ·  ${(src.Bitrate / 1e6).toFixed(1)} Mbps` : '';
    const out = [['PLAYING', m.direct ? 'Original file' : m.quality || !line.step ? qualities[m.quality].label : `Automatic: ${qualities[line.step].label}`], ['VIDEO FILE', v ? streamLabel(v) : ''], ['FILE', src?.Container ? src.Container.split(',')[0].toUpperCase() + rate : ''], ['AUDIO', m.tracks ? choiceLabel(m.tracks.audio, m.audio) : ''], ['SUBTITLES', m.tracks ? choiceLabel(m.tracks.subs, m.sub) : ''], ['SERVER', loadSession().server]].filter(([, x]) => x);
    return (
      <>
        <Txt x={30} y={40} w={390} s="large" b c={white}>Info</Txt>
        <Txt x={30} y={100} w={390} lines={7} c={dim}>{m.item?.Overview || m.title}</Txt>
        {out.map(([name, value], i) => <Box key={name} x={30} y={306 + i * 58}><Txt w={390} s="smallest" c={grey}>{name}</Txt><Txt y={22} w={390} b c={white}>{value}</Txt></Box>)}
      </>
    );
  }
}
