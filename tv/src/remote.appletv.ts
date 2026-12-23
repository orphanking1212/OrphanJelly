import { useEffect, useRef } from 'react';
import { BackHandler, TVEventControl, useTVEventHandler } from 'react-native';
import type { Key } from './keys';

const keys: Record<string, Key> = { up: 'up', down: 'down', left: 'left', right: 'right', swipeUp: 'up', swipeDown: 'down', swipeLeft: 'left', swipeRight: 'right', select: 'ok', longSelect: 'options', playPause: 'playpause', rewind: 'rewind', fastForward: 'forward' };

export function useRemote(onKey: (k: Key) => boolean, _onExit: () => void, isFirst: () => boolean) {
  const latest = useRef(onKey), first = useRef(isFirst);
  latest.current = onKey;
  first.current = isFirst;
  // On the first screen the Menu button is left to the Apple TV, which goes to its home screen.
  useEffect(() => {
    let ours: boolean | undefined;
    const share = () => { const want = !first.current(); if (want !== ours) { ours = want; if (want) TVEventControl.enableTVMenuKey(); else TVEventControl.disableTVMenuKey(); } };
    share();
    const timer = setInterval(share, 250);
    const s = BackHandler.addEventListener('hardwareBackPress', () => latest.current('back'));
    return () => { clearInterval(timer); s.remove(); };
  }, []);
  useTVEventHandler((e: { eventType: string; eventKeyAction?: number }) => {
    const k = keys[e.eventType];
    if (k && e.eventKeyAction !== 1) latest.current(k); // 1 is the button coming back up
  });
}
