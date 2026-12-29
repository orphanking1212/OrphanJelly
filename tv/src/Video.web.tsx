import { useEffect, useRef } from 'react';
import type Hls from 'hls.js/light';
import HlsLight from 'hls.js/light';
import { isSamsung } from './platform';
import type { VideoProps } from './videoTypes';

const probe = document.createElement('video');
const can = (type: string) => probe.canPlayType(type) !== '';
const isLg = /web0s|webos/i.test(navigator.userAgent);
/** What this TV says it plays by itself. A wrong yes is repaired by the server's converted stream. */
export function canPlayFile(container: string, video: string, tenBit: boolean, audio: string) {
  if (container !== 'mp4' && !(container === 'mkv' && (isSamsung || isLg || can('video/x-matroska')))) return false;
  if (!(video === 'h264' && !tenBit) && !(video === 'hevc' && can('video/mp4; codecs="hvc1.2.4.L153.B0"'))) return false;
  return audio === 'aac' || audio === 'mp3' || (audio === 'ac3' && can('audio/mp4; codecs="ac-3"')) || (audio === 'eac3' && can('audio/mp4; codecs="ec-3"'));
}
export const segmentContainer = 'ts';
/** HEVC inside a stream. A wrong yes is repaired by a converted one. */
export const canStreamHevc = () => can('video/mp4; codecs="hvc1.2.4.L153.B0"') && (can('application/vnd.apple.mpegurl') || !!window.MediaSource?.isTypeSupported('video/mp4; codecs="hvc1.2.4.L153.B0"'));

export function Video({ url, kind, start, onState, handle }: VideoProps) {
  const ref = useRef<HTMLVideoElement>(null);
  const tell = useRef(onState);
  tell.current = onState;
  useEffect(() => {
    const v = ref.current!;
    v.preload = 'auto';
    let hls: Hls | undefined, gone = false, ready = false, begin = start; // a jump asked for before the video is ready changes where it begins
    const say: VideoProps['onState'] = (s, why) => { if (!gone) tell.current(s, why); };
    const on = (name: string, f: () => void) => v.addEventListener(name, f);
    on('playing', () => say('playing'));
    on('pause', () => { if (!v.ended) say('paused'); });
    on('waiting', () => say('buffering'));
    on('ended', () => say('finished'));
    on('loadedmetadata', () => { ready = true; if (hls ? begin !== start : begin > 0) v.currentTime = begin; });
    const withLibrary = () => {
      v.removeAttribute('src');
      hls = new HlsLight({ startPosition: start > 0 ? start : -1, maxBufferLength: 60, maxMaxBufferLength: 180, maxBufferSize: 90 * 1000 * 1000, backBufferLength: 20, startFragPrefetch: true }) as unknown as Hls;
      hls.on(HlsLight.Events.ERROR, (_e, d) => { if (d.fatal) say('error', `${d.details}`); });
      hls.loadSource(url);
      hls.attachMedia(v);
    };
    const native = kind === 'file' || can('application/vnd.apple.mpegurl') || !HlsLight.isSupported();
    on('error', () => {
      if (hls) return; // the library reports its own trouble
      if (kind === 'hls' && HlsLight.isSupported()) { withLibrary(); play(); return; }
      say('error', v.error?.message || `video error ${v.error?.code}`);
    });
    const play = () => { v.play()?.catch((e: Error) => { if (e.name === 'NotAllowedError') say('paused'); }); };
    handle.current = { play, pause: () => v.pause(), seek: (t) => { if (ready) v.currentTime = t; else begin = t; }, position: () => (ready ? v.currentTime : begin), duration: () => (isFinite(v.duration) ? v.duration : 0) };
    say('buffering');
    if (native) v.src = url; else withLibrary();
    play();
    return () => { gone = true; handle.current = null; hls?.destroy(); v.pause(); v.removeAttribute('src'); v.load(); };
  }, [url]);
  return <video key={url} ref={ref} style={{ position: 'absolute', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: '#000' }} />;
}
