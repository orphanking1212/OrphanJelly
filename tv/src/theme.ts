// Themes in the Roku channel's order. c is background, accent, text, muted, card, heading.
import { load, save } from './storage';
import bg0 from './images/bg0.jpg';
import bg1 from './images/bg1.jpg';
import bg2 from './images/bg2.jpg';
import bg3 from './images/bg3.jpg';
import bg5 from './images/bg5.jpg';
import bg6 from './images/bg6.jpg';
import bg7 from './images/bg7.jpg';
import bg8 from './images/bg8.jpg';
import bg9 from './images/bg9.jpg';
import bg10 from './images/bg10.jpg';
import bg11 from './images/bg11.jpg';
import bg12 from './images/bg12.jpg';
import bg13 from './images/bg13.jpg';
import bg14 from './images/bg14.jpg';
import bg4_0 from './images/bg4_0.jpg';
import bg4_1 from './images/bg4_1.jpg';
import bg4_2 from './images/bg4_2.jpg';
import bg4_3 from './images/bg4_3.jpg';
import bg4_4 from './images/bg4_4.jpg';

export const themes: { n: string; b: string; c: string[] }[] = [
    { n: "System (dark)", b: "OrphanJelly", c: ['#111014', '#B9A7FF', '#F2EFF8', '#B3ACC4', '#1C1A24', '#E9D5FF'] },
    { n: "UwU Japanese", b: "UwUFlix", c: ['#FFF2F7', '#D6427A', '#3A2230', '#866273', '#FFFFFE', '#A82A5C'] },
    { n: "Mockflix", b: "MOCKFLIX", c: ['#050505', '#E50914', '#F5F5F5', '#A9A9A9', '#141414', '#FFFFFD'] },
    { n: "OrphanStyle", b: "ORPHANFLIX", c: ['#0B0B10', '#673AB7', '#F3EFFF', '#B0A8C8', '#1B1430', '#E9D5FF'] },
    { n: "Matrix Rain", b: "THE ORPHANAGE", c: ['#020603', '#22E06B', '#D6FFE1', '#7DB38D', '#07150B', '#85EEAE'] },
    { n: "Neon Grid", b: "ORPHANGRID", c: ['#04070F', '#22D3EE', '#E8FBFF', '#8FB0C2', '#0B1424', '#85E7F6'] },
    { n: "Mouse Plus", b: "MOUSE+", c: ['#0A1030', '#5B8CFF', '#F5F8FF', '#A7B4DA', '#161F4A', '#A5C0FF'] },
    { n: "Hoola", b: "hoola", c: ['#0B0C0F', '#1CE783', '#F4F6F8', '#A3A9B4', '#17191F', '#82F2BB'] },
    { n: "Maxxed", b: "MAXXED", c: ['#0B0618', '#9B5CFF', '#F6F1FF', '#B0A3CF', '#1A1036', '#C8A5FF'] },
    { n: "PrimeTime", b: "primetime", c: ['#0D1720', '#35B2F2', '#F2F7FA', '#9DB1C0', '#182634', '#90D5F8'] },
    { n: "Far Galaxy", b: "FAR GALAXY", c: ['#030306', '#FFD43B', '#FBF8EC', '#B1AD9C', '#12131A', '#FFE793'] },
    { n: "Hero Assembly", b: "ASSEMBLE", c: ['#0E0B10', '#E23B3B', '#FBF3EF', '#BCA6A4', '#1E171D', '#EF9393'] },
    { n: "Dark City", b: "DARK CITY", c: ['#090B0E', '#F0A92E', '#EEF1F4', '#9AA4AE', '#15191E', '#F7D08C'] },
    { n: "Wizard School", b: "WIZARDRY", c: ['#14080B', '#D9A441', '#FBF0DC', '#C3A892', '#271217', '#EACD96'] },
    { n: "Ring Quest", b: "RING QUEST", c: ['#0A100B', '#C9A24B', '#F3EEDC', '#A9B39B', '#182118', '#E1CC9C'] }
  ];
export const rainNames = ['Classic green', 'Green and teal', 'Cool mix', 'Neon mix', 'Full spectrum'];
export const matrixTheme = 4;
const rain = [bg4_0, bg4_1, bg4_2, bg4_3, bg4_4];
const backs = [bg0, bg1, bg2, bg3, rain[0], bg5, bg6, bg7, bg8, bg9, bg10, bg11, bg12, bg13, bg14];

const pick = (name: string, count: number) => { const i = parseInt(load(name), 10); return i >= 0 && i < count ? i : 0; };
export const themeIndex = () => pick('theme', themes.length);
export const rainIndex = () => pick('rain', rainNames.length);
export const changeTheme = (by: number) => save('theme', String((themeIndex() + by + themes.length) % themes.length));
export const changeRain = (by: number) => save('rain', String((rainIndex() + by + rainNames.length) % rainNames.length));

/** Letters on the accent: white or the background's color, whichever is easier to read. */
const light = (c: string) => [0.2126, 0.7152, 0.0722].reduce((sum, part, i) => sum + part * (parseInt(c.slice(1 + i * 2, 3 + i * 2), 16) / 255) ** 2.2, 0.05);
export const inkOn = (accent: string, bg: string) => { const a = light(accent), b = light(bg); return 1.05 / a >= Math.max(a, b) / Math.min(a, b) ? '#FFFFFF' : bg; };

export function look() {
  const i = themeIndex();
  const [bg, accent, text, muted, card, head] = themes[i].c;
  return { bg, accent, on: inkOn(accent, bg), text, muted, card, head, brand: themes[i].b, image: i === matrixTheme ? rain[rainIndex()] : backs[i] };
}
