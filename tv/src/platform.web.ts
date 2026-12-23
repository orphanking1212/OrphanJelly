type Tizen = { application: { getCurrentApplication(): { exit(): void } }; tvinputdevice: { registerKeyBatch(keys: string[]): void } };
declare const tizen: Tizen | undefined;
export const isSamsung = typeof tizen !== 'undefined';
/** Installed TV apps run from files; the browser version is opened from an address. */
export const inBrowser = /^http/.test(location.protocol);
const known: [RegExp, string][] = [[/vidaa|hisense/i, 'Hisense TV'], [/vizio|smartcast/i, 'Vizio TV'], [/titan|philips/i, 'Philips TV'], [/viera|panasonic/i, 'Panasonic TV'], [/bravia/i, 'Sony TV'], [/xbox/i, 'Xbox'], [/playstation/i, 'PlayStation'], [/web0s|webos/i, 'LG TV'], [/tizen|smart-?tv/i, 'Smart TV'], [/\bCrOS\b/, 'Chromebook']];
export const deviceName = !inBrowser ? (isSamsung ? 'Samsung TV' : 'LG TV') : (known.find(([k]) => k.test(navigator.userAgent))?.[1] ?? 'Browser');
export const moreKey = 'Right';
/** Opened from Jellyfin's own web folder, the server's address is already known. */
const at = location.pathname.lastIndexOf('/web/');
export const homeServer = inBrowser && at >= 0 ? location.origin + location.pathname.slice(0, at) : '';

if (isSamsung) {
  try { tizen!.tvinputdevice.registerKeyBatch(['MediaPlay', 'MediaPause', 'MediaPlayPause', 'MediaStop', 'MediaRewind', 'MediaFastForward']); } catch (e) { console.warn('media keys', e); }
}

export function closeApp() {
  if (isSamsung) tizen!.application.getCurrentApplication().exit();
  else if (inBrowser) return; // the remote code steps back out of the page
  else window.close();
}
