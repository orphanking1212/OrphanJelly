import { useEffect, useRef } from 'react';
import type { Key } from './keys';

// LG sends 461 for Back, Samsung 10009. 457 is LG's Info button, 10253 Samsung's Menu.
const keys: Record<number, Key> = { 37: 'left', 38: 'up', 39: 'right', 40: 'down', 13: 'ok', 27: 'back', 461: 'back', 10009: 'back', 415: 'play', 19: 'pause', 10252: 'playpause', 413: 'stop', 412: 'rewind', 417: 'forward', 457: 'options', 10253: 'options', 93: 'options' };

export function useRemote(onKey: (k: Key) => boolean, onExit: () => void) {
  const latest = useRef({ onKey, onExit });
  latest.current = { onKey, onExit };
  useEffect(() => {
    const h = (e: KeyboardEvent) => {
      // A keyboard may be plugged in: letters go to the text field.
      const k: Key | undefined = keys[e.keyCode] ?? (e.keyCode === 8 ? 'char:\b' : e.key.length === 1 ? `char:${e.key}` : undefined);
      if (!k) return;
      e.preventDefault();
      if (!latest.current.onKey(k) && k === 'back') latest.current.onExit();
    };
    document.addEventListener('keydown', h);
    return () => document.removeEventListener('keydown', h);
  }, []);
}
