import { useEffect, useRef } from 'react';
import { BackHandler } from 'react-native';
import { useTVEventHandler } from '@amazon-devices/react-native-kepler';
import type { Key } from './keys';

const keys: Record<string, Key> = { up: 'up', down: 'down', left: 'left', right: 'right', select: 'ok', menu: 'options', play: 'play', pause: 'pause', playpause: 'playpause', playPause: 'playpause', stop: 'stop', skip_backward: 'rewind', rewind: 'rewind', skip_forward: 'forward', fast_forward: 'forward', fastForward: 'forward' };

export function useRemote(onKey: (k: Key) => boolean, _onExit: () => void, _isFirst?: () => boolean) {
  const latest = useRef(onKey);
  latest.current = onKey;
  // True means Back was used; otherwise Fire TV closes the app, as it should on the first screen.
  useEffect(() => {
    const s = BackHandler.addEventListener('hardwareBackPress', () => latest.current('back'));
    return () => s.remove();
  }, []);
  useTVEventHandler((e: { eventType: string; eventKeyAction?: number }) => {
    const k = keys[e.eventType];
    if (k && e.eventKeyAction !== 1) latest.current(k); // 1 is the button coming back up
  });
}
