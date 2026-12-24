/** Skips that add up, and moving along the time bar. Same rules as lib/core/skip_stack.dart and PlayerView.brs. */
export const SKIP = 10, SKIP_LIMIT = 300;
export type Seek = { bar: boolean; from: number; to: number; presses: number; dir: number; sent: boolean };

/** Quick presses add 10 seconds each, up to five minutes. On the bar there is no limit, and it speeds up. */
export function addSeek(s: Seek | undefined, dir: number, bar: boolean, from: number, end: number): Seek {
  const c = s ?? { bar, from, to: from, presses: 0, dir, sent: false };
  const presses = c.dir === dir ? c.presses + 1 : 1;
  const by = !c.bar || presses <= 5 ? SKIP : presses <= 15 ? 30 : presses <= 40 ? 60 : Math.max(60, Math.round(end / 60));
  let to = c.to + dir * by;
  if (!c.bar) to = Math.min(c.from + SKIP_LIMIT, Math.max(c.from - SKIP_LIMIT, to));
  to = Math.max(0, end > 0 ? Math.min(to, Math.max(0, end - 1)) : to);
  return { ...c, to, presses, dir, sent: false };
}

export const seekSum = (s: Seek) => { const n = Math.round(s.to - s.from); return `${n < 0 ? '-' : '+'}${Math.abs(n)} s`; };
