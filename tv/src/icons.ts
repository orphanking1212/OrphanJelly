import replayW from './images/icons/replay-w.png'; import replayB from './images/icons/replay-b.png';
import prevW from './images/icons/skip_previous-w.png'; import prevB from './images/icons/skip_previous-b.png';
import nextW from './images/icons/skip_next-w.png'; import nextB from './images/icons/skip_next-b.png';
import backW from './images/icons/replay_10-w.png'; import backB from './images/icons/replay_10-b.png';
import fwdW from './images/icons/forward_10-w.png'; import fwdB from './images/icons/forward_10-b.png';
import playW from './images/icons/play_arrow-w.png'; import playB from './images/icons/play_arrow-b.png';
import pauseW from './images/icons/pause-w.png'; import pauseB from './images/icons/pause-b.png';
import audioW from './images/icons/audiotrack-w.png'; import audioB from './images/icons/audiotrack-b.png';
import subsW from './images/icons/subtitles-w.png'; import subsB from './images/icons/subtitles-b.png';
import videoW from './images/icons/high_quality-w.png'; import videoB from './images/icons/high_quality-b.png';
import infoW from './images/icons/info-w.png'; import infoB from './images/icons/info-b.png';
import favW from './images/icons/favorite-w.png'; import favB from './images/icons/favorite-b.png';
import nofavW from './images/icons/favorite_border-w.png'; import nofavB from './images/icons/favorite_border-b.png';
import seenW from './images/icons/check_circle-w.png'; import seenB from './images/icons/check_circle-b.png';
import unseenW from './images/icons/check_circle_outline-w.png'; import unseenB from './images/icons/check_circle_outline-b.png';
import seriesW from './images/icons/video_library-w.png'; import seriesB from './images/icons/video_library-b.png';
import listW from './images/icons/format_list_bulleted-w.png'; import listB from './images/icons/format_list_bulleted-b.png';

/** Material Icons by Google (CC BY 4.0), white and black: not every TV can recolor a picture. */
export const icons = {
  replay: [replayW, replayB], prev: [prevW, prevB], next: [nextW, nextB], back: [backW, backB], fwd: [fwdW, fwdB], play: [playW, playB], pause: [pauseW, pauseB], audio: [audioW, audioB], subs: [subsW, subsB],
  video: [videoW, videoB], info: [infoW, infoB], fav: [favW, favB], nofav: [nofavW, nofavB], seen: [seenW, seenB], unseen: [unseenW, unseenB], series: [seriesW, seriesB], list: [listW, listB],
};
export type IconName = keyof typeof icons;
