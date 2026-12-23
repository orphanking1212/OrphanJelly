import { chrono, eras, genreThemes, rules, type Era, type Rule } from './universeData';
import type { Item } from './util';

export type Collection = { Id: string; Name: string; items: Item[] };
export type Config = { moves?: { [k: string]: string }; names?: { [k: string]: string }; hidden?: { [k: string]: unknown }; chrono?: { [k: string]: string[] } } | undefined;
type Arc = { key: string; title: string; home: string; items: Item[] };
type Branch = { title: string; items: Item[]; list: boolean };
export type Universe = { name: string; items: Item[]; release: Item[]; arcs: Branch[] };

const norm = (s: string) => ` ${s.toLowerCase()} `.replace(/ the /g, ' ').replace(/ universe /g, ' ').trim();
const clean = (s = '') => s.toLowerCase().replace(/&/g, ' and ').replace(/'/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
const by = <T,>(key: (x: T) => string) => (a: T, b: T) => { const x = key(a), y = key(b); return x < y ? -1 : x > y ? 1 : 0; };
const dateKey = (it: Item) => (it.PremiereDate ?? '') + (it.ProductionYear ?? '');
const rank = (n: number) => `000000${n}`.slice(-6);

const compiled = rules.map((r) => ({ ...r, rx: r.re ? new RegExp(r.re, 'i') : undefined, nx: r.no ? new RegExp(r.no, 'i') : undefined }));
function ruleHit(r: Rule & { rx?: RegExp; nx?: RegExp }, it: { Name?: string; Studios?: { Name: string }[]; ProductionYear?: number }) {
  const title = it.Name ?? '';
  let hit = !!r.rx?.test(title) || !!it.Studios?.some((s) => r.st.some((w) => w.toLowerCase() === s.Name?.toLowerCase()));
  if (hit && r.nx) hit = !r.nx.test(title);
  return hit && (r.yr <= 0 || (it.ProductionYear ?? 0) >= r.yr);
}

function genreHome(it: Item) {
  let best = genreThemes[genreThemes.length - 1].n, top = 0;
  for (const t of genreThemes) {
    let score = 0;
    (it.Genres ?? []).forEach((g, i) => { if (t.g.includes(g)) score += i === 0 ? 1.5 : 1; });
    if (t.n === 'Animation Archipelago') score *= 1.8;
    if (t.n === 'Horror Wastes') score *= 1.3;
    if (t.n === 'Documentary Deep Space') score *= 1.5;
    if (score > top) { top = score; best = t.n; }
  }
  return best;
}

function eraHit(rule: Era, it: Item) {
  if (rule.movie) return it.Type !== 'Series';
  if (!rule.alts.length) return true;
  const n = clean(it.Name), y = it.ProductionYear ?? 0;
  return rule.alts.some((a) => (!a.re || new RegExp(a.re).test(n)) && !(a.lt > 0 && y >= a.lt) && !(a.ge > 0 && y < a.ge));
}

const sorted = (list: Item[], ranks?: Map<string, number>) => [...list].sort(by((it) => rank(ranks?.get(it.Id) ?? 999999) + dateKey(it)));

/** Saved or playlist order wins, then the universe's own timeline, then release. */
function timeline(key: string, name: string, branches: Branch[], list: Item[], saved?: string[]): Universe {
  let ranks = new Map<string, number>();
  if (saved) saved.forEach((id, i) => ranks.set(id, i));
  else {
    let score = 1;
    for (const t of chrono) {
      const rx = t.p.map((p) => new RegExp(p)), found = new Map<string, number>();
      let hits = t.n === key ? 99 : 0;
      for (const it of list) { const i = rx.findIndex((r) => r.test(clean(it.Name))); if (i >= 0) { found.set(it.Id, i); hits++; } }
      if (hits > score) { score = hits; ranks = found; }
    }
  }
  const line = sorted(list, ranks);
  if (eras[key]) {
    const kept = branches.filter((b) => b.list);
    let loose = branches.filter((b) => !b.list).reduce<Item[]>((a, b) => a.concat(b.items), []);
    for (const rule of eras[key]) {
      const mine = loose.filter((it) => eraHit(rule, it));
      loose = loose.filter((it) => !mine.includes(it));
      if (mine.length) kept.push({ title: rule.n, items: mine, list: false });
    }
    if (loose.length) kept.push({ title: 'Other', items: loose, list: false });
    branches = kept;
  }
  const place = new Map(line.map((it, i) => [it.Id, i] as [string, number]));
  const arcs = branches.map((b) => ({ ...b, items: b.list ? b.items : sorted(b.items, place) }))
    .sort(by((b) => rank(Math.min(999999, ...b.items.map((it) => place.get(it.Id) ?? 999999)))));
  return { name, items: line, release: sorted(list), arcs };
}

export function groupUniverses(all: Item[], config: Config, boxes: Collection[], lists: Collection[]): Universe[] {
  const arcs: Arc[] = [], used = new Set<string>(), orders: { [k: string]: string[] } = {}, plain: Collection[] = [];
  const add = (key: string, title: string, home: string, list: Item[]) => {
    const fresh = list.filter((it) => !used.has(it.Id) && !!used.add(it.Id));
    if (fresh.length) arcs.push({ key, title, home, items: fresh });
  };
  // "Universe | Arc" playlists claim titles first; chronology playlists only set order
  for (const pl of lists) {
    const parts = pl.Name.split(' | ');
    if (parts.length < 2) { plain.push(pl); continue; }
    const home = compiled.find((r) => norm(r.n) === norm(parts[0].trim()))?.n ?? parts[0].trim();
    if (/chrono|timeline|in.?universe/i.test(parts[1])) orders[home] = pl.items.map((it) => it.Id);
    else add(`p:${pl.Id}`, parts[1].trim(), home, pl.items);
  }
  for (const col of boxes) {
    let home = compiled.find((r) => ruleHit(r, col))?.n ?? '', best = 0;
    if (!home) for (const r of compiled) {
      const score = col.items.length ? col.items.filter((it) => ruleHit(r, it)).length / col.items.length : 0;
      if (score >= 0.6 && score > best) { best = score; home = r.n; }
    }
    add(`b:${col.Id}`, col.Name, home || col.Name.replace(' Collection', ''), col.items);
  }
  for (const pl of plain) add(`p:${pl.Id}`, 'Main', pl.Name, pl.items);
  for (const r of compiled) add(`s:${r.n}`, 'More titles', r.n, all.filter((it) => ruleHit(r, it)));
  // everything left goes to a genre universe, so nothing is dropped
  for (const t of genreThemes) add(`x:${t.n}`, 'Stand-alone', t.n, all.filter((it) => !used.has(it.Id) && genreHome(it) === t.n));

  const byKey = new Map<string, Arc[]>();
  for (const arc of arcs) { const key = config?.moves?.[arc.key] ?? arc.home; byKey.set(key, [...(byKey.get(key) ?? []), arc]); }
  const out: Universe[] = [];
  byKey.forEach((group, key) => {
    if (config?.hidden && key in config.hidden) return;
    // no "More titles" branches unless that is all the universe has
    let own = group.filter((a) => !a.key.startsWith('s:'));
    if (!own.length) own = group.map((a, i) => (i ? a : { ...a, title: 'Main' }));
    const branches = own.map((a) => { const list = a.key.startsWith('p:'); return { title: a.title, list, items: list ? a.items : [...a.items].sort(by(dateKey)) }; });
    out.push(timeline(key, config?.names?.[key] ?? key, branches, branches.reduce<Item[]>((x, b) => x.concat(b.items), []), config?.chrono?.[key] ?? orders[key]));
  });
  return out;
}
