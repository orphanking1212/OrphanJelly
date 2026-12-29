/** Fire TV has no HLS of its own: read the server's playlist and hand its pieces to the player. */
type Player = { src: string; currentTime: number; addEventListener(n: string, f: () => void): void };
type Piece = { url: string; from: number; to: number };
const AHEAD = 60, BEHIND = 20;

const resolve = (base: string, ref: string) => (/^https?:/.test(ref) ? ref : ref[0] === '/' ? base.replace(/^(https?:\/\/[^/]+).*/, '$1') + ref : base.replace(/\?.*$/, '').replace(/[^/]*$/, '') + ref);

export function parsePlaylist(text: string, url: string) {
  const pieces: Piece[] = [];
  let at = 0, length = 0;
  for (const line of text.split(/\r?\n/)) {
    if (line.startsWith('#EXTINF:')) length = parseFloat(line.slice(8));
    else if (line && line[0] !== '#') { pieces.push({ url: resolve(url, line), from: at, to: at + length }); at += length; }
  }
  const map = /#EXT-X-MAP:URI="([^"]+)"/.exec(text);
  return { pieces, length: at, init: map ? resolve(url, map[1]) : '' };
}

export function feedHls(player: Player, media: any, url: string, start: number, fail: (why: string) => void, moved: () => void, wanted: () => boolean) {
  let stopped = false, buffer: any, pieces: Piece[] = [], next = 0, busy = false, ended = false;
  // Fire TV ignores a jump to a part it has not been given yet, so the piece comes first and the jump after it.
  let target: number | null = start > 0 ? start : null, asked = 0;
  const bytes = async (u: string) => { const r = await fetch(u); if (!r.ok) throw new Error(`the server answered ${r.status}`); return new Uint8Array(await r.arrayBuffer()); };
  /** The piece after the current one is already fetched while that one is handed over. */
  const coming = new Map<number, Promise<Uint8Array>>();
  const grab = (list: Piece[], i: number) => {
    let p = coming.get(i);
    if (!p) { p = bytes(list[i].url).catch(() => bytes(list[i].url)); coming.set(i, p); p.catch(() => coming.delete(i)); }
    return p;
  };
  const text = async (u: string) => { const r = await fetch(u); if (!r.ok) throw new Error(`the server answered ${r.status}`); return r.text(); };
  const settle = (act: () => void) => new Promise<void>((done, bad) => {
    const end = () => { buffer.removeEventListener('updateend', end); buffer.removeEventListener('error', no); done(); };
    const no = () => { buffer.removeEventListener('updateend', end); buffer.removeEventListener('error', no); bad(new Error('the player refused a piece of the stream')); };
    buffer.addEventListener('updateend', end); buffer.addEventListener('error', no);
    act();
  });
  const bufferedTo = (t: number) => { const b = buffer.buffered; for (let i = 0; i < b.length; i++) if (t >= b.start(i) - 0.3 && t < b.end(i)) return b.end(i) as number; return t; };
  /** Pieces can start a few frames late. The player would wait in such a hole for ever, so aim just behind it. */
  const overHole = (t: number) => { const b = buffer.buffered; for (let i = 0; i < b.length; i++) if (t < b.start(i) && t >= b.start(i) - 0.5) return (b.start(i) as number) + 0.05; else if (t >= b.start(i) && t < b.end(i)) return t; return t; };
  const give = (e: unknown) => { if (!stopped) { stopped = true; clearInterval(timer); fail(e instanceof Error ? e.message : String(e)); } };

  async function pump() {
    if (stopped || busy || !buffer || !pieces.length) return;
    busy = true;
    try {
      if (target !== null) {
        const now = player.currentTime || 0;
        if (asked && now >= target - 1 && now < target + 6) { target = null; asked = 0; }
        else if (bufferedTo(target) > target + 0.5 && (!asked || (wanted() && Date.now() - asked > 3000))) { asked = Date.now(); player.currentTime = overHole(target); moved(); }
      } else if (wanted()) {
        const now = player.currentTime || 0, past = overHole(now);
        if (past !== now) player.currentTime = past;
      }
      const t = target ?? (player.currentTime || 0), reach = bufferedTo(t);
      if (reach - t < AHEAD) {
        // After a jump the piece needed is somewhere else.
        const piece = pieces.findIndex((p) => reach < p.to - 0.3);
        if (piece >= 0 && (piece < next - 1 || piece > next)) next = piece;
        if (piece >= 0 && next < pieces.length) {
          for (const i of Array.from(coming.keys())) if (i < next || i > next + 1) coming.delete(i);
          const now = grab(pieces, next);
          if (next + 1 < pieces.length) grab(pieces, next + 1);
          const data = await now;
          if (stopped) return;
          await settle(() => buffer.appendBuffer(data));
          coming.delete(next); next++; ended = false;
          if (t > BEHIND + 10 && buffer.buffered.length && buffer.buffered.start(0) < t - BEHIND - 10) await settle(() => buffer.remove(0, t - BEHIND));
        } else if (piece < 0 && !ended && media.readyState === 'open') { ended = true; media.endOfStream(); }
      }
    } catch (e) { give(e); } finally { busy = false; }
  }
  const timer = setInterval(pump, 250);

  // Everything is fetched before the player is attached: it only takes a stream in the moment it opens.
  async function open() {
    const master = await text(url);
    const lines = master.split(/\r?\n/), at = lines.findIndex((l) => l.startsWith('#EXT-X-STREAM-INF'));
    const codecs = /CODECS="([^"]+)"/.exec(lines[at] ?? '')?.[1] ?? 'avc1.640029,mp4a.40.2';
    const listUrl = resolve(url, lines.slice(at + 1).find((l) => l && l[0] !== '#') ?? '');
    const list = parsePlaylist(await text(listUrl), listUrl);
    const from = Math.max(0, list.pieces.findIndex((p) => start < p.to));
    if (list.pieces.length) grab(list.pieces, from);
    const head = list.init ? await bytes(list.init) : null;
    if (stopped) return;
    media.addEventListener('sourceopen', async () => {
      if (buffer || stopped) return;
      try {
        buffer = media.addSourceBuffer(`video/mp4; codecs="${codecs}"`);
        media.duration = list.length;
        if (head) await settle(() => buffer.appendBuffer(head));
        next = from;
        pieces = list.pieces;
        pump();
      } catch (e) { give(e); }
    });
    // Setting src loads it; a second load() would throw the stream away.
    player.src = (URL as any).createObjectURL(media);

  }
  open().catch(give);
  return {
    stop: () => { stopped = true; clearInterval(timer); },
    seek: (t: number) => { target = Math.max(0, t); asked = 0; ended = false; pump(); },
    position: () => target ?? (player.currentTime || 0),
  };
}
