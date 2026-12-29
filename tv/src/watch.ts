import { api, callServer, get, items, loadSession } from './api';
import { load, save } from './storage';
import { TICKS } from './util';

/** Saving the place in what was watched, so that Continue Watching is right the moment the home screen opens. */
type Kept = { user: string; ticks: number; at: string };
const read = (): { [id: string]: Kept } => { try { return JSON.parse(load('unsaved') || '{}'); } catch { return {}; } };
const keep = (id: string, k?: Kept) => { const all = read(); if (k) all[id] = k; else delete all[id]; save('unsaved', JSON.stringify(all)); };
const wait = (ms: number) => new Promise<void>((done) => setTimeout(done, ms));

let saving: Promise<unknown> = Promise.resolve();
/** Resolves once the last place is with the server, or after a moment when the server is slow. */
export const placeSaved = () => Promise.race([saving, wait(3000)]);

async function setPlace(id: string, ticks: number, at: string) {
  const s = loadSession(), body = { PlaybackPositionTicks: ticks, LastPlayedDate: at };
  const r = await api('POST', `/UserItems/${id}/UserData`, { userId: s.userId }, body);
  return r.status === 404 ? api('POST', `/Users/${s.userId}/Items/${id}/UserData`, undefined, body) : r;
}

/** Tells the server where watching stopped, after any report still on its way. */
export function stopped(id: string, body: { PositionTicks: number }, length: number, before: Promise<unknown>) {
  const s = loadSession(), ticks = body.PositionTicks, at = new Date().toISOString();
  keep(id, { user: s.userId, ticks, at });
  saving = (async () => {
    await Promise.race([before, wait(2000)]);
    for (let i = 0; i < 3; i++) {
      if (i) await wait(i * 1000);
      const r = await callServer(s.server, s.token, 'POST', '/Sessions/Playing/Stopped', undefined, body, 8000);
      if (!r.ok && (r.status === 0 || r.status >= 500)) continue;
      // The server forgets places in the first minutes of a title.
      if (r.ok && length >= 300 * TICKS && ticks >= 30 * TICKS && ticks <= length * 0.1) await setPlace(id, ticks, at);
      return keep(id);
    }
  })();
  return saving;
}

/** Hands over places from when the server could not be reached, unless the title was watched elsewhere since. */
export async function flush() {
  const all = read(), user = loadSession().userId;
  for (const id of Object.keys(all)) {
    const k = all[id];
    if (k.user !== user || Date.now() - Date.parse(k.at) < 15000) continue;
    const r = await get('/Items', { ids: id, enableUserData: true });
    if (!r.ok) return;
    const it = items(r)[0], last = Date.parse((it?.UserData as any)?.LastPlayedDate ?? '');
    if (it && !(last > Date.parse(k.at) + 20000)) {
      const done = it.RunTimeTicks && k.ticks > it.RunTimeTicks * 0.9 ? await api('POST', `/Users/${user}/PlayedItems/${id}`) : await setPlace(id, k.ticks, k.at);
      if (!done.ok && done.status !== 404) return;
    }
    keep(id);
  }
}
