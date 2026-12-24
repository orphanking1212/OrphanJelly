import type { Item } from './util';

// How close a title is to what somebody typed, mistakes included. lib/core/search_rank.dart and the Roku's
// oj_search.brs follow the same steps; test/search.json checks all three.

const from = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿ', to = 'aaaaaaceeeeiiiinoooooouuuuyy';
const numbers: { [word: string]: string } = { one: '1', two: '2', three: '3', four: '4', five: '5', six: '6', seven: '7', eight: '8', nine: '9', ten: '10', eleven: '11', twelve: '12', ii: '2', iii: '3', iv: '4', vi: '6', vii: '7', viii: '8', ix: '9' };
const small = ['the', 'a', 'an', 'of', 'and'];

/** Lower case words without accents or signs; "Two", "II" and "2" are the same word. */
export function words(s: string): string[] {
  let out = '';
  for (const c of s.toLowerCase()) {
    const i = from.indexOf(c);
    if (/[a-z0-9]/.test(c)) out += c;
    else if (i >= 0) out += to[i];
    else if (c === '&') out += ' and ';
    else if (c === "'" || c === '’' || c === '·') continue;
    else if (c < '\u0080' || (c >= '\u2000' && c <= '\u206f') || (c >= '\u3000' && c <= '\u303f')) out += ' ';
    else out += c;
  }
  return out.split(' ').filter(Boolean).map((w) => numbers[w] ?? w);
}
const plain = (w: string[]) => (w.length > 1 && ['the', 'a', 'an'].includes(w[0]) ? w.slice(1) : w);

/** Wrong, missing, extra and swapped letters between two words, or more than max. */
export function mistakes(a: string, b: string, max: number): number {
  if (Math.abs(a.length - b.length) > max) return max + 1;
  let before: number[] = [], last = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const row = [i]; let best = i;
    for (let j = 1; j <= b.length; j++) {
      let d = Math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) d = Math.min(d, before[j - 2] + 1);
      row[j] = d; if (d < best) best = d;
    }
    if (best > max) return max + 1;
    before = last; last = row;
  }
  return last[b.length];
}
const allowed = (n: number) => (n < 4 ? 0 : n < 8 ? 1 : 2);

function wordScore(q: string, t: string): number {
  if (q === t) return 100;
  if (t.startsWith(q)) return 90;
  const max = allowed(q.length);
  if (max && !/^\d+$/.test(q)) {
    const d = mistakes(q, t, max);
    if (d <= max) return 85 - d * 10;
    if (t.length > q.length && mistakes(q, t.slice(0, q.length), max) <= max) return 60;
  }
  return q.length >= 3 && t.includes(q) ? 50 : 0;
}

/** 100 for the title itself down to 0 for something else. */
export function searchScore(typed: string[], titled: string[], year?: number): number {
  const q = plain(typed), t = plain(titled);
  if (!q.length || !t.length) return 0;
  const qs = q.join(' '), ts = t.join(' '), qc = q.join(''), tc = t.join('');
  if (qs === ts) return 100;
  if (qc === tc) return 97;
  if (ts.startsWith(qs)) return 90;
  if (qc.length >= 3 && tc.startsWith(qc)) return 86;
  if ((' ' + ts).includes(' ' + qs)) return 80;
  let sum = 0, weight = 0, missed = 0;
  for (const w of q) {
    let best = 0;
    for (const x of t) { const s = wordScore(w, x); if (s > best) best = s; }
    if (!best && year && w === String(year)) best = 100;
    if (!best && small.includes(w)) continue;
    if (!best) missed++;
    sum += best * w.length; weight += w.length;
  }
  const mean = weight ? sum / weight : 0;
  let score = missed === 0 && weight ? 35 + mean * 0.4 : missed === 1 && q.length >= 3 ? 15 + mean * 0.25 : 0;
  const max = allowed(qc.length);
  if (qc.length >= 5 && score < 55) {
    if (mistakes(qc, tc, max) <= max) score = 55;
    else if (score < 45 && tc.length > qc.length && mistakes(qc, tc.slice(0, qc.length), max) <= max) score = 45;
  }
  if (score < 40 && qc.length >= 4 && tc.includes(qc)) score = 40;
  if (score < 38 && q.length === 1 && qc.length >= 3 && t.map((w) => w[0]).join('').startsWith(qc)) score = 38;
  return Math.floor(score);
}

export type Known = { it: Item; words: string[] };
/** The best matches first; far weaker ones are left out. */
export function rank(query: string, all: Known[]): { it: Item; score: number }[] {
  const q = words(query), genre = q.length === 1 && q[0].length >= 4 ? q[0] : '';
  const hits = all.map((k) => {
    let score = searchScore(q, k.words, k.it.ProductionYear);
    if (score < 30 && genre && k.it.Genres?.some((g) => words(g).join('').startsWith(genre))) score = 30;
    return { it: k.it, score: score && k.it.Type === 'BoxSet' ? score - 5 : score, n: k.words.length };
  }).filter((h) => h.score > 0);
  hits.sort((a, b) => b.score - a.score || a.n - b.n || (a.it.Name ?? '').localeCompare(b.it.Name ?? ''));
  const floor = hits.length ? hits[0].score - 50 : 0;
  return hits.filter((h) => h.score >= floor);
}
