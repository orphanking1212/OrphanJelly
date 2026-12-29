import { useEffect, useRef } from 'react';
import type { Key } from './keys';
import { inBrowser, maker } from './platform';

// LG sends 461 for Back, Samsung 10009. 457 is LG's Info button, 10253 Samsung's Menu. 179, 178, 177 and 176 are keyboard media keys.
const keys: Record<number, Key> = { 37: 'left', 38: 'up', 39: 'right', 40: 'down', 13: 'ok', 27: 'back', 461: 'back', 10009: 'back', 415: 'play', 19: 'pause', 10252: 'playpause', 179: 'playpause', 413: 'stop', 178: 'stop', 412: 'rewind', 177: 'rewind', 417: 'forward', 176: 'forward', 406: 'options', 457: 'options', 10253: 'options', 93: 'options' };

export function useRemote(onKey: (k: Key) => boolean, onExit: () => void, _isFirst?: () => boolean) {
  const latest = useRef({ onKey, onExit });
  latest.current = { onKey, onExit };
  useEffect(() => {
    const press = (k: Key): boolean => latest.current.onKey(k);
    const h = (e: KeyboardEvent) => {
      if (e.ctrlKey || e.altKey || e.metaKey) return;
      // A keyboard may be plugged in: letters go to the text field.
      const k: Key | undefined = keys[e.keyCode] ?? (e.keyCode === 8 ? 'char:\b' : e.key.length === 1 ? `char:${e.key}` : undefined);
      if (!k) return;
      e.preventDefault();
      // Where no text is being typed, Backspace is Back (Hisense and Vizio send it) and Space pauses.
      if (k !== 'back' && press(k)) return;
      if (k === 'char: ') press('playpause');
      if (k !== 'back' && k !== 'char:\b') return;
      if (browser?.tooSoon()) return;
      if (!press('back')) { if (browser) browser.leave(); else latest.current.onExit(); }
    };
    const browser = inBrowser ? browserExtras(press, () => latest.current.onExit()) : undefined;
    document.addEventListener('keydown', h);
    return () => { document.removeEventListener('keydown', h); browser?.stop(); };
  }, []);
}

/** What only the browser version needs: the browser's own Back, game controllers, and buttons for a mouse or a finger. */
function browserExtras(press: (k: Key) => boolean, exit: () => void) {
  const undo: (() => void)[] = [];
  const on = (target: Window | Document, name: string, f: (e: any) => void) => { target.addEventListener(name, f); undo.push(() => target.removeEventListener(name, f)); };

  // Some TVs tell the page about Back only by leaving it. A spare step in the history catches that.
  let caught = history.state?.orphanjelly === true, leaving = false, last = 0;
  const guard = () => { if (!caught && !leaving) { caught = true; history.pushState({ orphanjelly: true }, ''); } };
  const tooSoon = () => { const now = Date.now(), soon = now - last < 250; last = now; return soon; };
  const leave = () => { if (maker) return exit(); leaving = true; history.go(caught ? -2 : -1); setTimeout(() => { leaving = false; }, 1500); };
  on(window, 'popstate', () => {
    caught = false;
    if (leaving) return;
    if (tooSoon() || press('back')) guard(); else if (maker) { guard(); exit(); } else { leaving = true; history.back(); setTimeout(() => { leaving = false; }, 1500); }
  });
  on(document, 'keyup', guard); on(document, 'click', guard);

  const pad: { [button: number]: Key } = { 0: 'ok', 1: 'back', 2: 'options', 3: 'options', 4: 'rewind', 5: 'forward', 9: 'playpause', 12: 'up', 13: 'down', 14: 'left', 15: 'right' };
  let held: Key | undefined, again = 0, frame = 0;
  const poll = () => {
    frame = requestAnimationFrame(poll);
    let k: Key | undefined;
    for (const g of Array.from(navigator.getGamepads?.() ?? [])) {
      if (!g || k) continue;
      const b = g.buttons.findIndex((x, i) => x.pressed && !!pad[i]);
      if (b >= 0) k = pad[b];
      else if (Math.abs(g.axes[0] ?? 0) > 0.6) k = g.axes[0] < 0 ? 'left' : 'right';
      else if (Math.abs(g.axes[1] ?? 0) > 0.6) k = g.axes[1] < 0 ? 'up' : 'down';
    }
    const now = Date.now(), arrow = k === 'up' || k === 'down' || k === 'left' || k === 'right';
    if (k && (k !== held || (arrow && now > again))) {
      again = now + (k === held ? 110 : 420);
      if (k !== 'back') press(k); else if (!tooSoon() && !press('back')) leave();
    }
    held = k;
  };
  on(window, 'gamepadconnected', () => { if (!frame) poll(); });
  undo.push(() => cancelAnimationFrame(frame));

  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;right:24px;bottom:24px;width:192px;height:240px;z-index:9;display:none;touch-action:manipulation;-webkit-user-select:none;user-select:none';
  const button = (name: string, sign: string, x: number, y: number, k: Key, w = 60) => {
    const b = document.createElement('div');
    b.setAttribute('role', 'button'); b.setAttribute('aria-label', name); b.textContent = sign;
    b.style.cssText = `position:absolute;left:${x}px;top:${y}px;width:${w}px;height:54px;line-height:54px;text-align:center;font:600 18px/54px sans-serif;color:#fff;background:rgba(30,34,54,.85);border:1px solid rgba(255,255,255,.35);border-radius:10px;cursor:pointer`;
    b.onclick = () => { if (!press(k) && k === 'back') { leave(); } };
    box.appendChild(b);
  };
  button('Up', '▲', 66, 0, 'up'); button('Left', '◀', 0, 60, 'left'); button('OK', 'OK', 66, 60, 'ok'); button('Right', '▶', 132, 60, 'right'); button('Down', '▼', 66, 120, 'down');
  button('Back', 'Back', 0, 180, 'back', 93); button('More', 'More', 99, 180, 'options', 93);
  document.body.appendChild(box);
  undo.push(() => box.remove());
  let hide: ReturnType<typeof setTimeout> | undefined;
  const show = () => { box.style.display = 'block'; document.body.style.cursor = ''; clearTimeout(hide); hide = setTimeout(gone, 4000); };
  const gone = () => { box.style.display = 'none'; document.body.style.cursor = 'none'; };
  let seen = '';
  // A mouse "moves" once by itself when the page changes under it: only a new place counts.
  on(document, 'mousemove', (e: MouseEvent) => { const p = `${e.screenX},${e.screenY}`; if (seen && p !== seen) show(); seen = p; });
  on(document, 'touchstart', show); on(document, 'click', show); on(document, 'keydown', gone);
  undo.push(() => clearTimeout(hide));
  return { tooSoon, leave, stop: () => undo.forEach((f) => f()) };
}
