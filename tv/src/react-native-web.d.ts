import type { ComponentType, ReactNode } from 'react';
type Style = { [k: string]: unknown } | false | undefined;
type Props = { style?: Style | Style[]; children?: ReactNode };
export const View: ComponentType<Props>;
export const Text: ComponentType<Props & { numberOfLines?: number }>;
export const Image: ComponentType<{ style?: Style | Style[]; source: number | string | { uri: string }; resizeMode?: 'cover' | 'contain' | 'stretch' }>;
export const StyleSheet: { create<T extends { [k: string]: object }>(s: T): { [K in keyof T]: { [k: string]: unknown } }; absoluteFill: { [k: string]: unknown } };
export const Platform: { OS: string };
export const Easing: { cubic: (n: number) => number; out(f: (n: number) => number): (n: number) => number };
export namespace Animated {
  type Run = { start(): void; stop(): void };
  class Value { constructor(n: number); setValue(n: number): void }
  class ValueXY { constructor(p: { x: number; y: number }); setValue(p: { x: number; y: number }): void; getTranslateTransform(): object[] }
  const View: ComponentType<Props>;
  function timing(v: Value | ValueXY, o: object): Run;
}
export function useWindowDimensions(): { width: number; height: number };
export const AppState: { addEventListener(kind: 'change', f: (now: string) => void): { remove(): void } };
