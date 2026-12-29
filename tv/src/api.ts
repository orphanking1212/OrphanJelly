import { BLOCKED, kidsFilter, kidsPath } from './kids';
import { load, save } from './storage';
import { deviceName } from './platform';
import { deviceId, normalizeServer, seerrAddresses, type Item, type Source, type Stream } from './util';

export const VERSION = '1.0.6';
export type Session = { server: string; token: string; userId: string; userName: string; serverName: string; lastUser: string };
export type Seerr = { url: string; apiKey: string; signedIn: string; userName: string };
export type Params = { [k: string]: string | number | boolean | undefined };
export type Reply<T = any> = { ok: boolean; status: number; data?: T; error: string };

export const loadSession = (): Session => ({ server: load('server'), token: load('token'), userId: load('userId'), userName: load('userName'), serverName: load('serverName'), lastUser: load('lastUser') });
export function saveSession(s: Partial<Session>) {
  for (const k of Object.keys(s) as (keyof Session)[]) save(k, s[k] ?? '');
  if (s.userName) save('lastUser', s.userName);
}
export const clearSession = () => saveSession({ token: '', userId: '', userName: '', serverName: '' });
export const loggedIn = (s: Session) => !!(s.server && s.token && s.userId);

export const loadSeerr = (): Seerr => ({ url: load('seerrUrl'), apiKey: load('seerrApiKey'), signedIn: load('seerrSignedIn'), userName: load('seerrUserName') });
export function saveSeerr(s: Seerr) { save('seerrUrl', s.url); save('seerrApiKey', s.apiKey); save('seerrSignedIn', s.signedIn); save('seerrUserName', s.userName); }
export const seerrConnected = (s: Seerr) => !!(s.url && (s.apiKey || s.signedIn));

const query = (p: Params = {}) => Object.keys(p).filter((k) => p[k] !== undefined).map((k) => `${k}=${encodeURIComponent(String(p[k]))}`).join('&');
export function makeUrl(base: string, path: string, params?: Params) {
  const q = query(params);
  return normalizeServer(base) + path + (q ? (path.includes('?') ? '&' : '?') + q : '');
}
const auth = (token: string) => `MediaBrowser Client="OrphanJelly", Device="${deviceName}", DeviceId="${deviceId()}", Version="${VERSION}"${token ? `, Token="${token}"` : ''}`;

function problem(status: number, data: any) {
  const said = data && typeof data === 'object' ? data.message || data.Message || data.error || data.Error : '';
  if (typeof said === 'string' && said) return said;
  if (status === 401) return 'Not authorized. Sign in again or check your password.';
  if (status === 403) return 'The server refused this action.';
  if (status === 404) return 'Not found on the server.';
  if (status >= 500) return `Server error (HTTP ${status}).`;
  return status ? `Request failed (HTTP ${status}).` : 'Could not reach the server.';
}

async function request(method: string, url: string, headers: { [k: string]: string }, body: unknown, timeout: number, cookies = false): Promise<Reply> {
  const stop = new AbortController();
  const timer = setTimeout(() => stop.abort(), timeout);
  try {
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    const r = await fetch(url, { method, headers: { Accept: 'application/json', ...headers }, body: body === undefined ? undefined : JSON.stringify(body), signal: stop.signal, credentials: cookies ? 'include' : 'omit' });
    const text = await r.text();
    let data: any;
    try { data = text ? JSON.parse(text) : undefined; } catch { /* not every answer is JSON */ }
    return { ok: r.ok, status: r.status, data, error: r.ok ? '' : problem(r.status, data) };
  } catch {
    return { ok: false, status: 0, error: stop.signal.aborted ? 'Request timed out' : problem(0, undefined) };
  } finally { clearTimeout(timer); }
}

export const callServer = (server: string, token: string, method: string, path: string, params?: Params, body?: unknown, timeout = 15000) =>
  request(method, makeUrl(server, path, params), { Authorization: auth(token) }, body, timeout);

/** Called when the server says the sign-in is no longer valid. */
export const signedOut = { tell: () => {} };

export async function api(method: string, path: string, params?: Params, body?: unknown, timeout?: number): Promise<Reply> {
  const s = loadSession();
  const few = kidsPath(method, path) && params?.startIndex === undefined && Number(params?.limit) <= 20 ? Number(params!.limit) : 0;
  // In kids mode short lists ask for more, so that hidden titles leave no gaps.
  const ask = () => callServer(s.server, s.token, method, path, few ? { ...params, limit: few * 6 } : params, body, timeout);
  let r = await ask();
  // A hiccup of the network or the server is not an answer. Only questions are repeated, never changes.
  for (const ms of [400, 1200]) {
    if (method !== 'GET' || ![0, 502, 503, 504].includes(r.status)) break;
    await new Promise((done) => setTimeout(done, ms));
    r = await ask();
  }
  if (r.ok && kidsPath(method, path)) {
    r.data = await forKids(r.data, params?.includeItemTypes === 'BoxSet,Playlist');
    if (r.data === undefined) return { ok: false, status: 451, error: BLOCKED };
    if (few) { if (Array.isArray(r.data)) r.data = r.data.slice(0, few); else if (r.data.Items) r.data.Items = r.data.Items.slice(0, few); }
  }
  if (r.status === 401 && loadSession().token === s.token) { clearSession(); signedOut.tell(); }
  return r;
}
/** Takes out what is not for kids, whoever is watching. */
export function forKids(data: any, keepGroups = false) {
  const s = loadSession();
  return kidsFilter(data, async (ids) => items(await callServer(s.server, s.token, 'GET', '/Items', { ids, userId: s.userId })), s.server, keepGroups);
}
/** Whether this is the password of the signed-in account. Asked as another device: a second sign-in ends the first one of the same device. */
export async function passwordIs(pw: string) {
  const s = loadSession(), asker = (token: string) => ({ Authorization: auth(token).replace('DeviceId="', 'DeviceId="pin-') });
  const r = await request('POST', makeUrl(s.server, '/Users/AuthenticateByName'), asker(''), { Username: s.userName, Pw: pw }, 15000);
  if (r.ok) request('POST', makeUrl(s.server, '/Sessions/Logout'), asker(r.data?.AccessToken), undefined, 15000);
  return r.ok && r.data?.User?.Id === s.userId;
}
export const get = (path: string, params: Params = {}, timeout?: number) => api('GET', path, { userId: loadSession().userId, ...params }, undefined, timeout);
export const items = (r: Reply): Item[] => (Array.isArray(r.data) ? r.data : r.data?.Items) ?? [];

/** Seerr signs in with a cookie. The TV keeps it; the app never sees it. */
export function seerr(s: Seerr, method: string, path: string, params?: Params, body?: unknown) {
  return request(method, makeUrl(s.url, path, params), s.apiKey ? { 'X-Api-Key': s.apiKey } : {}, body, 20000, !s.apiKey);
}

/** The first address where Seerr answers. All are asked at once. */
export async function findSeerr(typed: string): Promise<{ url: string; reply: Reply }> {
  const urls = seerrAddresses(typed);
  const asked = urls.map((url) => seerr({ url, apiKey: '', signedIn: '', userName: '' }, 'GET', '/api/v1/status'));
  let first: Reply | undefined;
  for (let i = 0; i < urls.length; i++) {
    const reply = await asked[i];
    if (reply.ok && reply.data?.version) return { url: urls[i], reply };
    first ??= reply.ok ? { ...reply, ok: false, error: 'That address did not respond like a Seerr server.' } : reply;
  }
  return { url: normalizeServer(typed), reply: first ?? { ok: false, status: 0, error: 'Enter a Seerr server URL.' } };
}

export const imageUrl = (id: string, maxHeight: number, kind = 'Primary') => { const s = loadSession(); return id ? makeUrl(s.server, `/Items/${id}/Images/${kind}`, { maxHeight, quality: 90, ApiKey: s.token }) : ''; };
export const posterUrl = (it: Item) => imageUrl((it.Type === 'Episode' && it.SeriesId) || it.Id, 400);

// ---- playback

/** The first follows the connection: the best at first, a step down when the picture stops. The others are kept to exactly. */
export const qualities = [
  { label: 'Automatic', bitrate: 0, height: 0 },
  { label: '1080p · 10 Mbps', bitrate: 10000000, height: 1080 },
  { label: '720p · 4 Mbps', bitrate: 4000000, height: 720 },
  { label: '480p · 2 Mbps', bitrate: 2000000, height: 480 },
];

/** Bits per second that arrive from the server; 0 when it could not be measured. */
export async function lineSpeed() {
  const s = loadSession(), size = 2000000, stop = new AbortController(), timer = setTimeout(() => stop.abort(), 8000), from = Date.now();
  try {
    const r = await fetch(makeUrl(s.server, '/Playback/BitrateTest', { size, ApiKey: s.token }), { signal: stop.signal });
    return r.ok ? ((await r.arrayBuffer()).byteLength * 8000) / Math.max(1, Date.now() - from) : 0;
  } catch { return 0; } finally { clearTimeout(timer); }
}

/** hevc: this TV takes HEVC in a stream, so the server only repacks it, which starts far sooner than converting. */
export function streamUrl(itemId: string, source: Source | undefined, sourceId: string, playSessionId: string, audio: number, subtitle: number, quality: number, container: string, hevc = false) {
  const s = loadSession(), q = qualities[quality], video = source?.MediaStreams?.find((x) => x.Type === 'Video'), codec = (video?.Codec ?? '').toLowerCase();
  // The server repacks a file only when it fits under the limit, so a big H.264 file needs a limit above its own size.
  const repack = subtitle < 0 && ((codec === 'h264' && (video?.BitDepth ?? 8) <= 8) || (codec === 'hevc' && hevc));
  const most = q.bitrate || (repack ? Math.max(20000000, Math.round((source?.Bitrate ?? 0) * 1.2)) : 0);
  return makeUrl(s.server, `/Videos/${itemId}/master.m3u8`, {
    DeviceId: deviceId(), MediaSourceId: sourceId, VideoCodec: hevc && repack && codec === 'hevc' && !q.bitrate ? 'hevc,h264' : 'h264', AudioCodec: 'aac', AudioBitrate: 192000,
    VideoBitrate: most || 12000000, MaxStreamingBitrate: most || 20000000, TranscodingMaxAudioChannels: 2,
    'h264-profile': 'high,main,baseline,constrainedbaseline', 'h264-level': 41, PlaySessionId: playSessionId, ApiKey: s.token,
    SegmentContainer: hevc && repack && codec === 'hevc' && !q.bitrate ? 'mp4' : container, MinSegments: 1,
    // Pieces that begin between key frames show up as torn pictures.
    BreakOnNonKeyFrames: false,
    // The server ignores a height that comes without a width.
    ...(q.bitrate ? { MaxWidth: Math.round(q.height * 16 / 9), MaxHeight: q.height, AllowVideoStreamCopy: false, AllowAudioStreamCopy: false } : {}),
    AudioStreamIndex: audio >= 0 ? audio : undefined,
    ...(subtitle >= 0 ? { SubtitleStreamIndex: subtitle, SubtitleMethod: 'Encode' } : {}),
  });
}

export type Choice = { index: number; label: string };
export type Tracks = { sources: Source[]; source?: Source; sourceId: string; audio: Choice[]; subs: Choice[]; audioIndex: number; subtitleIndex: number };
export const streamLabel = (s: Stream) => (s.DisplayTitle || s.Title || s.Language || `Track ${s.Index}`).trim();
export const hasChoice = (list: Choice[], index?: number) => list.some((c) => c.index === index);
export const choiceLabel = (list: Choice[], index: number) => list.find((c) => c.index === index)?.label ?? '';

export function tracksOf(it: Item, sourceId = ''): Tracks {
  const sources = it.MediaSources ?? [];
  const source = sources.find((s) => s.Id === sourceId) ?? sources[0];
  const streams = source?.MediaStreams ?? it.MediaStreams ?? [];
  const list = (type: string) => streams.filter((s) => s.Type === type).map((s) => ({ index: s.Index, label: streamLabel(s) }));
  const audio = list('Audio'), subs = [{ index: -1, label: 'Off' }, ...list('Subtitle')];
  const da = source?.DefaultAudioStreamIndex, ds = source?.DefaultSubtitleStreamIndex;
  return { sources, source, sourceId: source?.Id || it.Id, audio, subs, audioIndex: hasChoice(audio, da) ? da! : audio[0]?.index ?? -1, subtitleIndex: hasChoice(subs, ds) ? ds! : -1 };
}

export type VideoChoice = { kind: 'source' | 'quality'; id: string; label: string };
export const videoChoices = (t: Tracks): VideoChoice[] => [
  ...(t.sources.length > 1 ? t.sources.map((s, i) => ({ kind: 'source' as const, id: s.Id, label: s.Name || `Version ${i + 1}` })) : []),
  ...qualities.map((q, i) => ({ kind: 'quality' as const, id: String(i), label: q.label })),
];

// ---- subtitles from the internet, found by the server's own plugins

export const languages = [['eng', 'English'], ['spa', 'Spanish'], ['fre', 'French'], ['ger', 'German'], ['ita', 'Italian'], ['por', 'Portuguese'], ['dut', 'Dutch'], ['pol', 'Polish'], ['rus', 'Russian'], ['ukr', 'Ukrainian'], ['tur', 'Turkish'], ['ara', 'Arabic'], ['hin', 'Hindi'], ['jpn', 'Japanese'], ['kor', 'Korean'], ['chi', 'Chinese']].map(([id, label]) => ({ id, label }));
export const languageName = (code: string) => languages.find((l) => l.id === code)?.label ?? code;
export type Found = { id: string; label: string };

export async function wantedSubtitleLanguage() {
  const r = await api('GET', '/Users/Me');
  return (r.data?.Configuration?.SubtitleLanguagePreference as string) || 'eng';
}
export const subtitleProblem = (r: Reply) => (r.status === 401 || r.status === 403 ? 'Your account may not download subtitles. The server owner can allow it.' : `Subtitles: ${r.error}`);
export const subtitlePath = (itemId: string, tail: string) => `/Items/${itemId}/RemoteSearch/Subtitles/${encodeURIComponent(tail)}`;
export function foundSubtitles(r: Reply): Found[] {
  const list: Found[] = (Array.isArray(r.data) ? r.data : []).filter((f: any) => f.Id).slice(0, 40)
    .map((f: any) => ({ id: f.Id, label: (f.Name || 'Subtitles') + (f.ProviderName ? `  (${f.ProviderName})` : '') }));
  return [...list, { id: '', label: 'Another language...' }];
}
/** The subtitle that is in after but was not in before, or -1. */
export function newSubtitle(before: Choice[], after: Choice[]) {
  const left = before.map((c) => c.label);
  for (const c of after) { const i = left.indexOf(c.label); if (i < 0) return c.index; left.splice(i, 1); }
  return -1;
}
/** A new file can renumber the streams: the same place in the list is the same sound track. */
export const sameTrack = (before: Choice[], after: Choice[], index: number) => after[before.findIndex((c) => c.index === index)]?.index ?? index;
