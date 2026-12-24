import { load, save } from './storage';

/** The same as lib/core/kids.dart in the main app: test/ratings.json checks both. */
export const kidsAges: [number, string][] = [[0, 'all ages (G, TV-G)'], [7, 'up to 7 (TV-Y7)'], [10, 'up to 10 (PG, TV-PG)'], [13, 'up to 13 (PG-13, 12)'], [15, 'up to 15 (TV-14, 15)'], [17, 'up to 17 (R, TV-MA)']];
export const PIN_LENGTH = 4;
export const BLOCKED = 'This title is not available in kids mode.';

const ages: { [rating: string]: number } = {};
const put = (age: number, names: string) => names.split(',').forEach((n) => { ages[n] = age; });
put(0, 'G,TV-G,TV-Y,U,E,AL,A,L,T,ALL,ALL AGES,TP,ATP,APTA,TE,BTL'); put(7, 'TV-Y7,TV-Y7-FV'); put(10, 'PG,TV-PG,GP'); put(13, 'PG-13'); put(14, 'TV-14'); put(15, 'M'); put(17, 'MA,R,TV-MA'); put(18, 'NC-17,X,XX,XXX,AO,R18,R18+,X18+');

/** The age a rating is meant for, or undefined when it says nothing. */
export function ratingAge(rating?: string | null): number | undefined {
  let r = (rating ?? '').trim().toUpperCase();
  if (!r) return undefined;
  if (r in ages) return ages[r];
  r = r.replace(/^(FSK|[A-Z]{2})[-: /]+/, '');
  if (r in ages) return ages[r];
  const n = /^[A-Z]{0,4}[- ]?(\d{1,2})[A-Z+]{0,3}$/.exec(r);
  return n ? Number(n[1]) : undefined;
}

export const kids = {
  get on() { return load('kidsOn') === '1'; }, set on(v: boolean) { save('kidsOn', v ? '1' : ''); },
  get age() { return Number(load('kidsAge') || 10); }, set age(v: number) { save('kidsAge', String(v)); },
  get unrated() { return load('kidsUnrated') === '1'; }, set unrated(v: boolean) { save('kidsUnrated', v ? '1' : ''); },
  get pin() { return load('kidsPin'); }, set pin(v: string) { save('kidsPin', v); },
};

type Title = { Id?: string; Type?: string; OfficialRating?: string; SeriesId?: string };
const titles = ['Movie', 'Series', 'Season', 'Episode', 'Video', 'MusicVideo', 'Trailer', 'Program', 'Recording', 'TvChannel'], groups = ['BoxSet', 'Playlist'];
const judged = (i: any): i is Title => !!i && typeof i.Id === 'string' && (titles.includes(i.Type) || groups.includes(i.Type));
const shows = new Map<string, string | undefined>();

/** Lists of titles and single titles, not the rest of what the server answers. */
export const kidsPath = (method: string, path: string) => kids.on && method === 'GET' && /^\/(Items|Shows)\b/.test(path);

/** What is left of an answer in kids mode, or undefined when it was one hidden title. */
export async function kidsFilter(data: any, ask: (ids: string) => Promise<Title[]>, server: string, keepGroups: boolean): Promise<any> {
  const list: any[] | undefined = Array.isArray(data) ? data : Array.isArray(data?.Items) ? data.Items : undefined;
  const found = (list ?? [data]).filter(judged);
  if (!found.length) return data;
  // Episodes and seasons rarely carry a rating: their show's counts, too.
  const missing = Array.from(new Set(found.map((i) => i.SeriesId).filter((id): id is string => !!id && !shows.has(server + id))));
  for (let at = 0; at < missing.length; at += 50) (await ask(missing.slice(at, at + 50).join(','))).forEach((s) => shows.set(server + s.Id, s.OfficialRating));
  const allows = (i: any) => {
    if (!judged(i)) return true;
    const known = [ratingAge(i.OfficialRating), i.SeriesId ? ratingAge(shows.get(server + i.SeriesId)) : undefined].filter((a): a is number => a !== undefined);
    return known.length ? Math.max(...known) <= kids.age : kids.unrated || (keepGroups && groups.includes(i.Type!));
  };
  if (!list) return allows(data) ? data : undefined;
  const kept = list.filter(allows);
  return Array.isArray(data) ? kept : { ...data, Items: kept };
}
