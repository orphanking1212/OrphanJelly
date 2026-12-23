type Tizen = { application: { getCurrentApplication(): { exit(): void } }; tvinputdevice: { registerKeyBatch(keys: string[]): void } };
declare const tizen: Tizen | undefined;
export const isSamsung = typeof tizen !== 'undefined';
export const deviceName = isSamsung ? 'Samsung TV' : 'LG TV';
export const moreKey = 'Right';

if (isSamsung) {
  try { tizen!.tvinputdevice.registerKeyBatch(['MediaPlay', 'MediaPause', 'MediaPlayPause', 'MediaStop', 'MediaRewind', 'MediaFastForward']); } catch (e) { console.warn('media keys', e); }
}

export function closeApp() {
  if (isSamsung) tizen!.application.getCurrentApplication().exit();
  else window.close();
}
