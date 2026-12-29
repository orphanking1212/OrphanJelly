/** A new order for the rows of titles at every start and after a long break. Same as lib/core/shuffle.dart. */
let seed = Math.floor(Math.random() * 2 ** 30), since = Date.now();
export const again = (n = Math.floor(Math.random() * 2 ** 30)) => { seed = n; since = Date.now(); };
/** Called when the home screen opens: half an hour away counts as a new start. */
let seen = Date.now();
export function visit() { if (Date.now() - Math.max(seen, since) > 30 * 60000) again(); seen = Date.now(); }

function score(id: string) {
  let h = seed ^ 0x811c9dc5;
  for (let i = 0; i < id.length; i++) h = Math.imul(h ^ id.charCodeAt(i), 0x01000193);
  h ^= h >>> 15; h = Math.imul(h, 0x2c1b3c6d);
  return (h ^ (h >>> 12)) >>> 0;
}
/** row gives every row an order of its own, else the same titles would follow each other in all of them. */
export const shuffled = <T extends { Id: string }>(list: T[], row = '') => list.map((x) => ({ x, n: score(row + x.Id) })).sort((a, b) => a.n - b.n).map((e) => e.x);
