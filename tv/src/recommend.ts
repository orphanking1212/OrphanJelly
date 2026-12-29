import { get, items } from './api';
import { shuffled } from './shuffle';
import type { Item } from './util';

/** Titles like the ones watched last, best first, and the highest rated unwatched ones when there is little to go by. */
export async function recommendations(): Promise<{ title: string; list: Item[] }[]> {
  const fields = 'PrimaryImageAspectRatio,Overview';
  const [seen, best] = await Promise.all([
    get('/Items', { recursive: true, includeItemTypes: 'Movie,Episode', filters: 'IsPlayed', sortBy: 'DatePlayed', sortOrder: 'Descending', limit: 20 }),
    get('/Items', { recursive: true, includeItemTypes: 'Movie,Series', filters: 'IsUnplayed', sortBy: 'CommunityRating', sortOrder: 'Descending', limit: 120, fields }),
  ]);
  const seeds: { id: string; name: string }[] = [];
  for (const it of items(seen)) {
    const id = it.SeriesId ?? it.Id;
    if (!seeds.some((s) => s.id === id)) seeds.push({ id, name: it.SeriesName ?? it.Name ?? '' });
  }
  // The last one watched, and three others of the last twenty.
  const from = [...seeds.slice(0, 1), ...shuffled(seeds.slice(1).map((s) => ({ Id: s.id, id: s.id }))).slice(0, 3)];
  const like = await Promise.all(from.map((s) => get(`/Items/${s.id}/Similar`, { limit: 30, fields })));
  const used = new Set(seeds.map((s) => s.id));
  const fresh = (it: Item) => !used.has(it.Id) && !it.UserData?.Played && !it.UserData?.PlaybackPositionTicks && ['Movie', 'Series'].includes(it.Type ?? '');
  const because = like.length ? shuffled(items(like[0]).filter(fresh), 'because').slice(0, 12) : [];
  // Titles like several of the watched ones come first.
  const points = new Map<string, { it: Item; n: number }>();
  like.forEach((r) => items(r).filter(fresh).forEach((it, i) => { const p = points.get(it.Id) ?? { it, n: 0 }; p.n += 30 - i; points.set(it.Id, p); }));
  const list = Array.from(points.values()).sort((a, b) => b.n - a.n).map((p) => p.it);
  const chosen = shuffled([...shuffled(list.slice(0, 36)).slice(0, 11), ...shuffled(items(best).filter((it) => fresh(it) && !points.has(it.Id)))].slice(0, 16), 'for you');
  return [{ title: 'Recommended for You', list: chosen }, ...(because.length >= 3 ? [{ title: `Because You Watched ${seeds[0].name}`, list: because }] : [])].filter((r) => r.list.length);
}
export const moreLikeThis = async (id: string) => items(await get(`/Items/${id}/Similar`, { limit: 12, fields: 'Overview' }));
