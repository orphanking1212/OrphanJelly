import { useEffect, useRef, useState } from 'react';
import { StyleSheet, View } from 'react-native';
import { KeplerVideoView, MediaSource, VideoPlayer } from '@amazon-devices/react-native-w3cmedia';
import { feedHls } from './hls.kepler';
import type { VideoProps } from './videoTypes';

/** HEVC and surround formats differ between Fire TVs, so the server converts them. */
export const canPlayFile = (container: string, video: string, tenBit: boolean, audio: string) =>
  container === 'mp4' && video === 'h264' && !tenBit && (audio === 'aac' || audio === 'mp3');
export const segmentContainer = 'mp4';
export const canStreamHevc = () => false;

export function Video({ url, kind, start, onState, handle }: VideoProps) {
  const [player, setPlayer] = useState<VideoPlayer>();
  const tell = useRef(onState);
  tell.current = onState;
  useEffect(() => {
    const p = new VideoPlayer();
    let gone = false, wanted = true, feed: ReturnType<typeof feedHls> | undefined;
    const say: VideoProps['onState'] = (s, why) => { if (!gone) tell.current(s, why); };
    say('buffering');
    p.initialize().then(() => {
      if (gone) return p.deinitialize();
      const on = (name: string, f: () => void) => p.addEventListener(name, f);
      on('playing', () => say('playing'));
      on('pause', () => { if (!p.ended && !wanted) say('paused'); });
      on('waiting', () => say('buffering'));
      on('ended', () => say('finished'));
      on('error', () => say('error', p.error?.message || `video error ${p.error?.code}`));
      on('loadedmetadata', () => { if (start > 0 && !feed) p.currentTime = start; });
      handle.current = { play: () => { wanted = true; p.play(); }, pause: () => { wanted = false; p.pause(); }, seek: (t) => { if (feed) { say('buffering'); feed.seek(t); } else p.currentTime = t; }, position: () => (feed ? feed.position() : p.currentTime || 0), duration: () => (isFinite(p.duration) ? p.duration || 0 : 0) };
      p.autoplay = true;
      if (kind === 'file') p.src = url;
      else feed = feedHls(p, new MediaSource(), url, start, (why) => say('error', why), () => { if (wanted) p.play(); else say('paused'); }, () => wanted);
      setPlayer(p);
    }).catch((e: unknown) => say('error', String(e)));
    return () => {
      gone = true; handle.current = null; feed?.stop(); setPlayer(undefined);
      try { p.pause(); p.deinitialize(); } catch { /* never started */ }
    };
  }, [url]);
  return <View style={StyleSheet.absoluteFill}>{player ? <KeplerVideoView showControls={false} videoPlayer={player} /> : null}</View>;
}
