import { useEffect, useRef, useState } from 'react';
import { StyleSheet } from 'react-native';
import Player, { type VideoRef } from 'react-native-video';
import type { VideoProps } from './videoTypes';

/** Every Apple TV that runs this app plays HEVC and Dolby Digital. A wrong yes is repaired by the server's converted stream. */
export const canPlayFile = (container: string, video: string, tenBit: boolean, audio: string) =>
  (container === 'mp4' || container === 'mov') && ((video === 'h264' && !tenBit) || video === 'hevc') && ['aac', 'mp3', 'ac3', 'eac3'].includes(audio);
export const segmentContainer = 'ts';
export const canStreamHevc = () => true;

export function Video({ url, kind, start, onState, handle }: VideoProps) {
  const ref = useRef<VideoRef>(null), at = useRef(start), length = useRef(0), ready = useRef(false), over = useRef(false), moving = useRef(false);
  const [paused, setPaused] = useState(false);
  const still = useRef(false);
  still.current = paused;
  useEffect(() => {
    onState('buffering');
    handle.current = {
      play: () => setPaused(false), pause: () => setPaused(true),
      seek: (t) => { at.current = t; if (ready.current) ref.current?.seek(t); },
      position: () => at.current, duration: () => length.current,
    };
    return () => { handle.current = null; };
  }, [url]);
  return (
    <Player ref={ref} preferredForwardBufferDuration={60} source={{ uri: url, type: kind === 'hls' ? 'm3u8' : undefined, startPosition: start > 0 ? start * 1000 : undefined }} style={StyleSheet.absoluteFill}
      paused={paused} controls={false} resizeMode="contain" progressUpdateInterval={250} ignoreSilentSwitch="ignore"
      onLoad={(e) => { length.current = isFinite(e.duration) ? e.duration : 0; ready.current = true; if (Math.abs(at.current - start) > 1) ref.current?.seek(at.current); }}
      onProgress={(e) => { if (ready.current && !over.current) at.current = e.currentTime; }}
      onPlaybackStateChanged={({ isPlaying }) => { moving.current = isPlaying; if (over.current) return; if (isPlaying) onState('playing'); else if (still.current) onState('paused'); }}
      onBuffer={({ isBuffering }) => { if (over.current) return; if (isBuffering) onState('buffering'); else if (moving.current) onState('playing'); }}
      onEnd={() => { over.current = true; onState('finished'); }}
      onError={(e) => onState('error', e.error?.localizedDescription || e.error?.errorString || 'the video could not be played')} />
  );
}
