import { get, items } from './api';
import type { Item } from './util';

/** Titles like the ones watched last, best first, and the highest rated unwatched ones when there is little to go by. */
export async function recommendations(): Promise<{ title: string; list: Item[] }[]> {
  const fields = 'PrimaryImageAspectRatio,Overview';
  const [seen, best] = await Promise.all([
    get('/Items', { recursive: true, includeItemTypes: 'Movie,Episode', filters: 'IsPlayed', sortBy: 'DatePlayed', sortOrder: 'Descending', limit: 20 }),
    get('/Items', { recursive: true, includeItemTypes: 'Movie,Series', filters: 'IsUnplayed', sortBy: 'CommunityRating', sortOrder: 'Descending', limit: 20, fields }),
  ]);
  const seeds: { id: string; name: string }[] = [];
  for (const it of items(seen)) {
    const id = it.SeriesId ?? it.Id;
    if (!seeds.some((s) => s.id === id)) seeds.push({ id, name: it.SeriesName ?? it.Name ?? '' });
  }
  const like = await Promise.all(seeds.slice(0, 4).map((s) => get(`/Items/${s.id}/Similar`, { limit: 16, fields })));
  const used = new Set(seeds.map((s) => s.id));
  const fresh = (it: Item) => !used.has(it.Id) && !it.UserData?.Played && !it.UserData?.PlaybackPositionTicks && ['Movie', 'Series'].includes(it.Type ?? '');
  const because = like.length ? items(like[0]).filter(fresh).slice(0, 12) : [];
  // Titles like several of the watched ones come first.
  const points = new Map<string, { it: Item; n: number }>();
  like.forEach((r) => items(r).filter(fresh).forEach((it, i) => { const p = points.get(it.Id) ?? { it, n: 0 }; p.n += 16 - i; points.set(it.Id, p); }));
  const list = Array.from(points.values()).sort((a, b) => b.n - a.n).map((p) => p.it);
  for (const it of items(best).filter(fresh)) if (!list.some((x) => x.Id === it.Id)) list.push(it);
  return [{ title: 'Recommended for You', list: list.slice(0, 16) }, ...(because.length >= 3 ? [{ title: `Because You Watched ${seeds[0].name}`, list: because }] : [])].filter((r) => r.list.length);
}
export const moreLikeThis = async (id: string) => items(await get(`/Items/${id}/Similar`, { limit: 12, fields: 'Overview' }));
