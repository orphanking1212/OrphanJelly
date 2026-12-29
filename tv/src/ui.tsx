import { memo, useEffect, useReducer, useRef, useState, type ReactNode } from 'react';
import { Animated, Easing, Image, Platform, StyleSheet, Text, View } from 'react-native';
import { PIN_LENGTH } from './kids';
import { icons, type IconName } from './icons';
import { look } from './theme';

/** Every position in this app is in the Roku channel's 1280x720 units; k turns them into this screen's. */
export const screen = { k: 1 };
const u = (n: number | undefined) => (n === undefined ? undefined : n * screen.k);
export const sizes = { smallest: 17, small: 20, medium: 25, large: 32 };
export type Size = keyof typeof sizes;

/** A plain object that outlives redraws, and a redraw. The screens are written like the Roku ones. */
export function useModel<T extends object>(make: () => T): [T, () => void] {
  const ref = useRef<T | null>(null);
  if (!ref.current) ref.current = make();
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  return [ref.current, redraw];
}

type Place = { x?: number; y?: number; w?: number; h?: number };
export const Box = ({ x = 0, y = 0, w, h, c, r, o, clip, mid, children }: Place & { c?: string; r?: number; o?: number; clip?: boolean; mid?: boolean; children?: ReactNode }) => (
  <View style={{ position: 'absolute', left: u(x), top: u(y), width: u(w), height: u(h), backgroundColor: c, borderRadius: u(r), opacity: o, overflow: clip ? 'hidden' : 'visible', ...(mid ? { alignItems: 'center', justifyContent: 'center' } : {}) }}>{children}</View>
);

export function Txt({ x = 0, y = 0, w, h, s = 'small', b, c, align = 'left', mid, lines, children }: Place & { s?: Size; b?: boolean; c: string; align?: 'left' | 'center' | 'right'; mid?: boolean; lines?: number; children?: ReactNode }) {
  const size = sizes[s], line = size * 1.22;
  return (
    <View style={{ position: 'absolute', left: u(x), top: u(y), width: u(w), height: u(h), justifyContent: mid ? 'center' : 'flex-start' }}>
      <Text numberOfLines={lines ?? 1} style={{ color: c, fontSize: u(size), lineHeight: u(line), fontWeight: b ? '700' : '400', textAlign: align }}>{children}</Text>
    </View>
  );
}

/** One big letter, as large as asked. */
export const Letter = ({ x = 0, y = 0, w, h, size, c, children }: { x?: number; y?: number; w: number; h: number; size: number; c: string; children: string }) => (
  <View style={{ position: 'absolute', left: x * screen.k, top: y * screen.k, width: w * screen.k, height: h * screen.k, alignItems: 'center', justifyContent: 'center' }}>
    <Text style={{ color: c, fontSize: size * screen.k, lineHeight: size * 1.2 * screen.k, fontWeight: '700' }}>{children}</Text>
  </View>
);

export const Pic = ({ x = 0, y = 0, w, h, src, fit = 'cover' }: Place & { src: string | number; fit?: 'cover' | 'contain' | 'stretch' }) =>
  src === '' ? null : <Image source={typeof src === 'string' && /^(https?|data):/.test(src) ? { uri: src } : src} resizeMode={fit} style={{ position: 'absolute', left: u(x), top: u(y), width: u(w), height: u(h) }} />;

/** Runs from 0 to 1 again each time the key changes. Fire TV never shows React Native's own animations, so this one draws every step. */
function useSteps(key: string, ms: number) {
  const [at, setAt] = useState(1), first = useRef(true);
  useEffect(() => {
    if (first.current) { first.current = false; return; }
    const begin = Date.now();
    let frame = 0;
    const step = () => { const p = Math.min(1, (Date.now() - begin) / ms); setAt(p); if (p < 1) frame = requestAnimationFrame(step); };
    step();
    return () => cancelAnimationFrame(frame);
  }, [key]);
  return at;
}

type SlideProps = { x?: number; y?: number; ms?: number; children?: ReactNode };
/** Glides to its place when the place changes. */
export const Slide = Platform.OS === 'web' ? WebSlide : StepSlide;
function StepSlide({ x = 0, y = 0, ms = 160, children }: SlideProps) {
  const from = useRef({ x, y }), shown = useRef({ x, y }), to = useRef({ x, y });
  const moved = to.current.x !== x || to.current.y !== y;
  if (moved) { from.current = shown.current; to.current = { x, y }; }
  const at = useSteps(`${x},${y}`, ms), p = moved ? 0 : 1 - Math.pow(1 - at, 3);
  shown.current = { x: from.current.x + (x - from.current.x) * p, y: from.current.y + (y - from.current.y) * p };
  return <View style={{ position: 'absolute', left: u(shown.current.x), top: u(shown.current.y) }}>{children}</View>;
}
function WebSlide({ x = 0, y = 0, ms = 160, children }: SlideProps) {
  const v = useRef<Animated.ValueXY | null>(null);
  if (!v.current) v.current = new Animated.ValueXY({ x: x * screen.k, y: y * screen.k });
  useEffect(() => {
    const a = Animated.timing(v.current!, { toValue: { x: x * screen.k, y: y * screen.k }, duration: ms, easing: Easing.out(Easing.cubic), useNativeDriver: false });
    a.start();
    return () => a.stop();
  }, [x, y]);
  return <Animated.View style={{ position: 'absolute', left: 0, top: 0, transform: v.current.getTranslateTransform() }}>{children}</Animated.View>;
}

/** A small round button. The chosen one is filled and says what it does. */
export function RoundButton({ x, y, icon, label, on, size = 52, wide = 0 }: { x: number; y: number; icon: IconName; label: string; on: boolean; size?: number; wide?: number }) {
  const art = size * 0.6, dark = '#101014';
  return (
    <>
      <Box x={x} y={y} w={wide || size} h={size} r={size / 2} c={on ? '#FFFFFF' : 'rgba(255,255,255,0.16)'}>
        <Pic x={wide ? 16 : (size - art) / 2} y={(size - art) / 2} w={art} h={art} src={icons[icon][on ? 1 : 0]} fit="contain" />
        {!!wide && <Txt x={22 + art} w={wide - art - 40} h={size} b mid c={on ? dark : '#FFFFFF'}>{label}</Txt>}
      </Box>
      {on && !wide && <Txt x={x + size / 2 - 150} y={y + size + 6} w={300} s="smallest" b align="center" c="#FFFFFF">{label}</Txt>}
    </>
  );
}

export function Backdrop() {
  const l = look();
  return <><Box w={1280} h={720} c={l.bg} /><Pic w={1280} h={720} src={l.image} fit="stretch" /></>;
}

// ---- cards

export type CardData = { id: string; type: string; title: string; sub: string; poster: string; w: number; h: number; progress?: number; badge?: number };
export const Card = memo(function Card({ x, y, d, focus }: { x: number; y: number; d: CardData; focus: boolean; look: string }) {
  const l = look();
  return (
    <Box x={x} y={y} w={d.w + 8} h={d.h + 58}>
      {focus && <Box w={d.w + 8} h={d.h + 8} c={l.accent} />}
      <Box x={4} y={4} w={d.w} h={d.h} c={l.card} />
      <Pic x={4} y={4} w={d.w} h={d.h} src={d.poster} />
      {d.type === 'All' && <Txt x={4} y={4} w={d.w} h={d.h} s="medium" b mid align="center" c={l.accent}>See all</Txt>}
      {!!d.progress && <Box x={4} y={d.h - 1} w={(d.w * d.progress) / 100} h={5} c={l.accent} />}
      {d.badge !== undefined && <Box x={d.w - 34} y={12} w={30} h={30} c={d.badge >= 4 ? '#22C55E' : '#F59E0B'}><Txt w={30} h={30} b mid align="center" c="#000001">{d.badge >= 4 ? '✓' : '…'}</Txt></Box>}
      <Txt x={4} y={d.h + 10} w={d.w} s="smallest" c={l.text}>{d.title}</Txt>
      <Txt x={4} y={d.h + 32} w={d.w} s="smallest" c={l.muted}>{d.sub}</Txt>
    </Box>
  );
});

// ---- rows that scroll sideways under each other. The chosen row is always the top one.

export type Row = { title: string; cards: CardData[] };
export class RowsState {
  /** Rows that arrive later go under the others, so nothing moves away from the cursor. */
  add(rows: Row[]) {
    for (const row of rows) {
      let at = 0; this.rows.push(row);
      this.xs.push(row.cards.map((c) => { const x = at; at += c.w + 8 + this.gap; return x; }));
      this.heights.push(Math.max(...row.cards.map((c) => c.h)) + 112); this.cols.push(0); this.offs.push(0);
    }
  }
  r = 0; cols: number[] = []; offs: number[] = [];
  xs: number[][]; heights: number[]; key = Math.random();
  constructor(public rows: Row[], private gap: number) {
    this.xs = rows.map((row) => { let at = 0; return row.cards.map((c) => { const x = at; at += c.w + 8 + gap; return x; }); });
    this.heights = rows.map((row) => Math.max(...row.cards.map((c) => c.h)) + 112);
    rows.forEach((_, i) => { this.cols[i] = 0; this.offs[i] = 0; });
  }
  get card(): CardData | undefined { return this.rows[this.r]?.cards[this.cols[this.r]]; }
  /** False when the key has nowhere to go. */
  press(k: string): boolean {
    const { r } = this;
    if (k === 'up') { if (r === 0) return false; this.r--; return true; }
    if (k === 'down') { if (r < this.rows.length - 1) this.r++; return true; }
    if (k !== 'left' && k !== 'right') return false;
    const c = Math.min(this.rows[r].cards.length - 1, Math.max(0, this.cols[r] + (k === 'left' ? -1 : 1)));
    this.cols[r] = c;
    this.show(r);
    return true;
  }
  /** Scrolls a row so that its chosen card can be seen. */
  show(r: number) {
    const c = this.cols[r];
    const x = this.xs[r][c], w = this.rows[r].cards[c].w + 8;
    if (x < this.offs[r]) this.offs[r] = x;
    if (x + w > this.offs[r] + 1200) this.offs[r] = x + w - 1200;
  }
}
export function Rows({ s, focused, lookKey, y = 162 }: { s: RowsState; focused: boolean; lookKey: string; y?: number }) {
  const l = look();
  const top: number[] = []; let at = 0;
  for (const h of s.heights) { top.push(at); at += h; }
  return (
    <Box x={40} y={y} w={1240} h={720 - y} clip>
      <Slide y={-top[s.r]}>
        {s.rows.map((row, r) => r < s.r - 1 || r > s.r + 3 ? null : (
          <Box key={r} y={top[r]} w={1240} h={s.heights[r]}>
            <Txt x={4} y={12} w={1100} b c={l.text}>{row.title}</Txt>
            <Slide x={-s.offs[r]}>
              {row.cards.map((d, c) => (s.xs[r][c] < s.offs[r] - 500 || s.xs[r][c] > s.offs[r] + 1500 ? null
                : <Card key={c} x={s.xs[r][c]} y={48} d={d} focus={focused && r === s.r && c === s.cols[r]} look={lookKey} />))}
            </Slide>
          </Box>
        ))}
      </Slide>
    </Box>
  );
}

// ---- grids

export class GridState {
  i = 0; first = 0; key = Math.random();
  /** x and y are the corner, pitch the distance between cards, rows how many fit on the screen. */
  constructor(public cards: CardData[], public x: number, public y: number, public cols: number, public pitchX: number, public pitchY: number, public rows: number) {}
  get card(): CardData | undefined { return this.cards[this.i]; }
  jump(i: number) { this.i = i; this.follow(); }
  private follow() {
    const row = Math.floor(this.i / this.cols);
    if (row < this.first) this.first = row;
    if (row >= this.first + this.rows) this.first = row - this.rows + 1;
  }
  press(k: string): boolean {
    const { i, cols, cards } = this;
    if (k === 'up') { if (i < cols) return false; this.i -= cols; }
    else if (k === 'down') { if (Math.floor(i / cols) < Math.floor((cards.length - 1) / cols)) this.i = Math.min(cards.length - 1, i + cols); }
    else if (k === 'left') { if (i % cols > 0) this.i--; }
    else if (k === 'right') { if (i % cols < cols - 1 && i < cards.length - 1) this.i++; }
    else return false;
    this.follow();
    return true;
  }
}
export function Grid({ s, focused, lookKey }: { s: GridState; focused: boolean; lookKey: string }) {
  return (
    <Box x={s.x - 4} y={s.y} w={1280 - s.x} h={720 - s.y} clip>
      <Slide y={-s.first * s.pitchY}>
        {s.cards.map((d, i) => { const row = Math.floor(i / s.cols); return row < s.first - 1 || row > s.first + s.rows + 1 ? null
          : <Card key={i} x={(i % s.cols) * s.pitchX} y={row * s.pitchY} d={d} focus={focused && i === s.i} look={lookKey} />; })}
      </Slide>
    </Box>
  );
}

// ---- tabs with one underline that slides between them, dimmed while the focus is elsewhere

export function TabBar({ x, y, labels, at, focused, barWidth = 1200 }: { x: number; y: number; labels: string[]; at: number; focused: boolean; barWidth?: number }) {
  const l = look(), w = Math.min(168, Math.floor(barWidth / Math.max(1, labels.length)));
  return (
    <Box x={x} y={y} w={barWidth} h={50}>
      {labels.map((t, i) => <Txt key={i} x={i * w} w={w - 4} h={42} s="smallest" b mid align="center" lines={2} c={l.text}>{t}</Txt>)}
      <Slide x={at * w + 14} y={43}><Box w={w - 32} h={4} c={l.accent} o={focused ? 1 : 0.45} /></Slide>
    </Box>
  );
}

// ---- the two rows at the top of the home screen: tabs with a line under the open one, and sections as pills

const widths = (labels: string[], pad: number) => { let at = 0; return labels.map((t) => { const w = pad + t.length * 10.2, x = at; at += w; return { x, w }; }); };
type Bar = { x: number; y: number; w: number; labels: string[]; at: number; open: number; focused: boolean };
export function Tabs({ x, y, w, labels, at, open, focused }: Bar) {
  const l = look(), p = widths(labels, 30);
  return (
    <Box x={x} y={y} w={w} h={48}>
      {labels.map((t, i) => { const on = focused && i === at; return (
        <Box key={i} x={p[i].x} w={p[i].w} h={40} r={8} c={on ? l.accent : undefined}><Txt w={p[i].w} h={40} s="smallest" b mid align="center" c={on ? l.on : i === open ? l.accent : l.text}>{t}</Txt></Box>); })}
      {p[open] && <Slide x={p[open].x + 14} y={43}><Box w={p[open].w - 28} h={4} r={2} c={l.accent} /></Slide>}
    </Box>
  );
}
export function Chips({ x, y, w, labels, at, open, focused }: Bar) {
  const l = look(), p = widths(labels, 46), c = p[at] ?? p[0], shift = Math.max(0, c.x + c.w - w);
  return (
    <Box x={x} y={y} w={w} h={38} clip>
      <Slide x={-shift}>
        {labels.map((t, i) => { const on = focused && i === at; return (
          <Box key={i} x={p[i].x} w={p[i].w - 10} h={38} r={19} c={on ? l.accent : l.card}><Txt w={p[i].w - 10} h={38} s="smallest" b mid align="center" c={on ? l.on : i === open ? l.accent : l.muted}>{t}</Txt></Box>); })}
      </Slide>
    </Box>
  );
}

// ---- messages and the keyboard, drawn over everything

export type Dialog = { kind: 'message'; title: string; text: string; buttons: string[]; pick(i: number): void; at: number };
export type Keyboard = { kind: 'keyboard'; title: string; hint: string; value: string; secret: boolean; done(text: string | null): void; row: number; col: number; shift: boolean; suggest?: (typed: string) => string[]; ideas: string[] };
export type PinPad = { kind: 'pin'; title: string; text: string; value: string; row: number; col: number; done(pin: string): void };
type Shown = Dialog | Keyboard | PinPad | null;
export const overlay = { now: null as Shown, redraw: () => {} };
const show = (o: Shown) => { overlay.now = o; overlay.redraw(); };
export const ask = (title: string, text: string, buttons: string[], pick: (i: number) => void) => show({ kind: 'message', title, text, buttons, pick, at: 0 });
export const askPinPad = (title: string, text: string, done: (pin: string) => void) => show({ kind: 'pin', title, text, value: '', row: 1, col: 1, done });
export const typeText = (title: string, value: string, hint: string, done: (text: string | null) => void, secret = false, suggest?: (typed: string) => string[]) => show({ kind: 'keyboard', title, value, hint, secret, done, row: 0, col: 0, shift: false, suggest, ideas: suggest?.(value) ?? [] });

const keyRows = ['abcdefghij', 'klmnopqrst', 'uvwxyz0123', '456789.:/-', '_@?=&+%~#,'].map((r) => r.split(''));
const pinRows = [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['Del', '0', 'Cancel']];
const actions = ['Shift', 'Del', 'Space', 'Clear', 'Done', 'Cancel'];
const symbols: { [k: string]: string } = { '.': '!', ':': ';', '/': '\\', '-': '|', _: '$', '@': '^', '?': '*', '=': '(', '&': ')', '+': '[', '%': ']', '~': '"', '#': "'", ',': '`' };
const shifted = (c: string) => symbols[c] ?? c.toUpperCase();

export function overlayKey(k: string): boolean {
  const o = overlay.now;
  if (!o) return false;
  if (o.kind === 'message') {
    if (k === 'up' && o.at > 0) o.at--;
    else if (k === 'down' && o.at < o.buttons.length - 1) o.at++;
    else if (k === 'ok') { show(null); o.pick(o.at); return true; }
    else if (k === 'back') { show(null); return true; }
    overlay.redraw();
    return true;
  }
  if (o.kind === 'pin') {
    const type = (c: string) => { o.value += c; if (o.value.length === PIN_LENGTH) { show(null); o.done(o.value); } };
    const key = pinRows[o.row][o.col];
    if (k === 'back' || (k === 'ok' && key === 'Cancel')) { show(null); return true; }
    if (k === 'up') o.row = (o.row + 3) % 4;
    else if (k === 'down') o.row = (o.row + 1) % 4;
    else if (k === 'left') o.col = (o.col + 2) % 3;
    else if (k === 'right') o.col = (o.col + 1) % 3;
    else if (k === 'char:\b' || (k === 'ok' && key === 'Del')) o.value = o.value.slice(0, -1);
    else if (/^char:\d$/.test(k)) type(k[5]);
    else if (k === 'ok') type(key);
    overlay.redraw();
    return true;
  }
  const finish = (text: string | null) => { show(null); o.done(text); };
  // Titles that fit what was typed so far are one more row under the keys.
  const len = () => (o.row === 6 ? o.ideas.length : o.row === 5 ? actions.length : 10), rows = o.ideas.length ? 7 : 6, was = o.value;
  if (k === 'char:\b') o.value = o.value.slice(0, -1);
  else if (k.startsWith('char:')) o.value += k.slice(5);
  else if (k === 'up') o.row = (o.row + rows - 1) % rows;
  else if (k === 'down') o.row = (o.row + 1) % rows;
  else if (k === 'left') o.col = (o.col + len() - 1) % len();
  else if (k === 'right') o.col = (o.col + 1) % len();
  else if (k === 'back') { finish(null); return true; }
  else if (k === 'ok') {
    if (o.row === 6) { finish(o.ideas[o.col]); return true; }
    if (o.row < 5) { const c = keyRows[o.row][o.col]; o.value += o.shift ? shifted(c) : c; o.shift = false; }
    else switch (actions[o.col]) {
      case 'Shift': o.shift = !o.shift; break;
      case 'Del': o.value = o.value.slice(0, -1); break;
      case 'Space': o.value += ' '; break;
      case 'Clear': o.value = ''; break;
      case 'Done': finish(o.value); return true;
      case 'Cancel': finish(null); return true;
    }
  }
  if (o.suggest && o.value !== was) { o.ideas = o.suggest(o.value); if (o.row === 6) o.row = 5; }
  if (o.col >= len()) o.col = len() - 1;
  overlay.redraw();
  return true;
}

export function Overlay() {
  const o = overlay.now, l = look();
  if (!o) return null;
  if (o.kind === 'message') {
    const rows = Math.min(o.buttons.length, 7), first = Math.max(0, Math.min(o.at - 3, o.buttons.length - rows)), h = 170 + rows * 58;
    return (
      <Box w={1280} h={720} c="rgba(0,0,0,0.6)">
        <Box x={340} y={(720 - h) / 2} w={600} h={h} c={l.card} r={10}>
          <Txt x={36} y={26} w={528} s="medium" b c={l.head}>{o.title}</Txt>
          <Txt x={36} y={72} w={528} h={60} lines={2} c={l.text}>{o.text}</Txt>
          {o.buttons.slice(first, first + rows).map((b, i) => { const on = first + i === o.at; return (
            <Box key={i} x={36} y={140 + i * 58} w={528} h={50} r={6} c={on ? l.accent : l.bg}><Txt x={16} w={496} h={50} mid b c={on ? l.on : l.text}>{b}</Txt></Box>); })}
        </Box>
      </Box>
    );
  }
  if (o.kind === 'pin') {
    return (
      <Box w={1280} h={720} c="rgba(0,0,0,0.7)">
        <Box x={400} y={90} w={480} h={540} c={l.card} r={14}>
          <Txt x={20} y={26} w={440} s="medium" b align="center" c={l.head}>{o.title}</Txt>
          <Txt x={30} y={66} w={420} h={48} lines={2} align="center" s="smallest" c={l.muted}>{o.text}</Txt>
          {[0, 1, 2, 3].map((i) => <Box key={i} x={160 + i * 44} y={128} w={24} h={24} r={12} c={l.muted}>{i >= o.value.length ? <Box x={3} y={3} w={18} h={18} r={9} c={l.card} /> : <Box w={24} h={24} r={12} c={l.accent} />}</Box>)}
          {pinRows.map((row, r) => row.map((t, c) => { const on = r === o.row && c === o.col; return (
            <Box key={t} x={60 + c * 124} y={178 + r * 84} w={112} h={72} r={10} c={on ? l.accent : l.bg}><Txt w={112} h={72} s={t.length > 1 ? 'small' : 'large'} mid b align="center" c={on ? l.on : l.text}>{t}</Txt></Box>); }))}
        </Box>
      </Box>
    );
  }
  const shown = o.secret ? '•'.repeat(o.value.length) : o.value;
  return (
    <Box w={1280} h={720} c={l.bg}>
      <Box x={60} y={20} w={1160} h={680} c={l.card} />
      <Txt x={90} y={38} w={1100} s="medium" b c={l.text}>{o.title}</Txt>
      <Txt x={90} y={86} w={1100} s="medium" c={l.accent}>{(shown.length > 70 ? '…' + shown.slice(-70) : shown) + '|'}</Txt>
      <Txt x={90} y={134} w={1100} c={l.muted}>{o.hint}</Txt>
      {[...keyRows, actions].map((row, r) => row.map((t, c) => { const on = r === o.row && c === o.col; return (
        <Box key={`${r}.${c}`} x={90 + c * 110} y={210 + r * 54} w={104} h={48} r={4} c={on ? l.accent : t === 'Shift' && o.shift ? l.bg : undefined}>
          <Txt w={104} h={48} mid b align="center" c={on ? l.on : l.text}>{r < 5 && o.shift ? shifted(t) : t}</Txt>
        </Box>); }))}
      {o.ideas.map((t, i) => { const on = o.row === 6 && i === o.col, w = Math.floor(1094 / Math.max(3, o.ideas.length)); return (
        <Box key={i} x={90 + i * w} y={546} w={w - 10} h={50} r={25} c={on ? l.accent : l.bg}><Txt x={14} w={w - 38} h={50} s="smallest" b mid align="center" c={on ? l.on : l.text}>{t}</Txt></Box>); })}
      <Txt x={90} y={o.ideas.length ? 610 : 564} w={1100} c={l.muted}>Arrows: move    OK: type key    Back: cancel</Txt>
      <Txt x={90} y={o.ideas.length ? 640 : 604} w={1100} lines={o.ideas.length ? 1 : 2} c={l.muted}>{o.ideas.length ? 'Pick a title above, or Done to see everything that fits.' : o.suggest ? 'Titles appear here while you type. Small mistakes are fine.' : 'Choose Done on the bottom row to save this field, or Cancel to discard changes.'}</Txt>
    </Box>
  );
}

/** Fades away when out is set, and is back at once when it is not. */
export function Fade({ out, children }: { out: boolean; children?: ReactNode }) {
  const at = useSteps(String(out), 600);
  return <View style={{ position: 'absolute', left: 0, top: 0, opacity: out ? 1 - at : 1 }}>{children}</View>;
}
