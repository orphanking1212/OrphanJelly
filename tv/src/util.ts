import { load, save } from './storage';

export type Item = {
  Id: string; Name?: string; Type?: string; SeriesId?: string; SeriesName?: string; ParentIndexNumber?: number; IndexNumber?: number;
  ProductionYear?: number; PremiereDate?: string; OfficialRating?: string; CommunityRating?: number; RunTimeTicks?: number; Overview?: string;
  Genres?: string[]; Studios?: { Name: string }[]; People?: { Name: string; Role?: string; Type?: string }[]; CollectionType?: string;
  UserData?: { Played?: boolean; IsFavorite?: boolean; PlaybackPositionTicks?: number; PlayedPercentage?: number };
  MediaSources?: Source[]; MediaStreams?: Stream[];
};
export type Stream = { Index: number; Type: string; Codec?: string; BitDepth?: number; DisplayTitle?: string; Title?: string; Language?: string };
export type Source = { Id: string; Name?: string; Container?: string; Bitrate?: number; MediaStreams?: Stream[]; DefaultAudioStreamIndex?: number; DefaultSubtitleStreamIndex?: number };

export const TICKS = 10000000;
const pad = (n: number) => (n < 10 ? '0' : '') + n;

export function formatTime(seconds: number) {
  const t = Math.max(0, Math.floor(seconds || 0));
  const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60;
  return h > 0 ? `${h}:${pad(m)}:${pad(t % 60)}` : `${m}:${pad(t % 60)}`;
}

export function runLength(ticks?: number) {
  const mins = Math.floor((ticks ?? 0) / 600000000);
  if (mins <= 0) return '';
  return mins < 60 ? `${mins}m` : `${Math.floor(mins / 60)}h ${mins % 60}m`;
}

export function clock(offsetSec: number) {
  const d = new Date(Date.now() + offsetSec * 1000);
  const h = d.getHours();
  return `${h % 12 || 12}:${pad(d.getMinutes())}${h >= 12 ? ' PM' : ' AM'}`;
}

export function itemSubtitle(it: Item) {
  if (it.Type === 'Episode') {
    if (it.ParentIndexNumber || it.IndexNumber) return `S${it.ParentIndexNumber ?? 0} E${it.IndexNumber ?? 0}`;
    if (it.SeriesName) return it.SeriesName;
  }
  return it.ProductionYear ? String(it.ProductionYear) : it.Type ?? '';
}

/** The episodes before and after one, in the server's order. Specials lead to specials, regular episodes to regular ones. */
export function neighbours(all: Item[], id: string): { prev?: Item; next?: Item } {
  const me = all.find((e) => e.Id === id), special = (e?: Item) => e?.ParentIndexNumber === 0;
  if (!me) return {};
  const list = all.filter((e, i) => special(e) === special(me) && all.findIndex((x) => x.Id === e.Id) === i), at = list.findIndex((e) => e.Id === id);
  return { prev: list[at - 1], next: list[at + 1] };
}
/** A video also "finishes" when the connection breaks. Only its last bit is the end. Same as lib/core/playback/ending.dart. */
export const reallyEnded = (at: number, length: number) => (length <= 0 ? at > 30 : at >= Math.max(length - Math.max(20, length * 0.02), length * 0.5));

export const resumeSeconds = (it: Item) => Math.floor((it.UserData?.PlaybackPositionTicks ?? 0) / TICKS);

export function normalizeServer(url: string) {
  let u = url.trim();
  if (!u) return '';
  if (!/^https?:\/\//i.test(u)) u = 'http://' + u;
  return u.replace(/([^/:])\/+$/, '$1');
}
export const looksLikeServer = (url: string) => /^https?:\/\/[^\s/]+/i.test(url.trim());

/** A server message without its HTML. Link addresses stay, since a TV cannot open them. */
export const plainText = (html: string) => html
  .replace(/<a[^>]*href=["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi, '$2 ($1)')
  .replace(/<[^>]*>/g, ' ').replace(/&nbsp;/gi, ' ').replace(/&amp;/gi, '&').replace(/\s+/g, ' ').trim();

export const randomHex = (n: number) => { let s = ''; while (s.length < n) s += Math.floor(Math.random() * 16).toString(16); return s; };

/** Stays the same between starts, so the server does not list a new device every time. */
export function deviceId() {
  let id = load('deviceId');
  if (!id) { id = randomHex(32); save('deviceId', id); }
  return id;
}

/** Every address worth trying for what someone typed, likeliest first; the same rules as the phone app's seerr_address.dart. */
export function seerrAddresses(input: string): string[] {
  const m = /^(https?:\/\/)?([^/]+)(\/.*)?$/i.exec(input.trim().split(/[?#]/)[0]);
  if (!m || /^https?:$/i.test(m[2])) return [];
  const [, scheme, host] = m, path = (m[3] ?? '').replace(/\/+$/, '');
  const short = path.replace(/\/(login|setup|discover|requests|issues|users|profile|settings|movie|tv|api\/v1)(\/.*)?$/, '');
  const port = /:\d+$/.test(host), name = /[a-z]/i.test(host) && host.includes('.') && host[0] !== '[';
  const schemes = scheme?.toLowerCase() === 'https://' ? ['https://'] : scheme && port ? ['http://'] : name && !port ? ['https://', 'http://'] : ['http://', 'https://'];
  const all: string[] = [];
  for (const p of [path, short]) for (const s of schemes) all.push(s + host + p);
  if (!port && schemes.length > 1) all.push(`http://${host}:5055`);
  return all.filter((a, i) => all.indexOf(a) === i);
}
