import { get, items, loadSession } from './api';
import { kids } from './kids';
import { rank, words, type Known } from './match';

let index: Known[] = [], owner = '', loadedAt = 0, loading: Promise<void> | undefined;
/** Every title of the library, kept for ten minutes, so that typing gets answers at once. */
export function loadTitles(): Promise<void> {
  const s = loadSession(), who = [s.server, s.userId, kids.on, kids.age, kids.unrated].join('|');
  if (who !== owner) { owner = who; index = []; loadedAt = 0; loading = undefined; }
  if (Date.now() - loadedAt < 600000) return Promise.resolve();
  return (loading ??= (async () => {
    const r = await get('/Items', { recursive: true, includeItemTypes: 'Movie,Series,BoxSet', sortBy: 'SortName', fields: 'Genres' }, 90000);
    if (who !== owner) return;
    loading = undefined;
    if (r.ok) { index = items(r).map((it) => ({ it, words: words(it.Name ?? '') })); loadedAt = Date.now(); }
  })());
}
export const search = (query: string) => rank(query, index);
export const suggest = (typed: string) => (typed.trim().length < 2 ? [] : search(typed).slice(0, 5).map((h) => h.it.Name ?? ''));
