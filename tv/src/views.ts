import { useEffect } from 'react';
import type { Key } from './keys';
import type { VideoHandle } from './videoTypes';

export type PlayPayload = { itemId?: string; title?: string; startTicks?: number; sourceId?: string; audioIndex?: number; subtitleIndex?: number; quality?: number; queue?: { id: string; type: string }[]; from?: ViewName };
export type ViewName = 'login' | 'profiles' | 'home' | 'search' | 'details' | 'settings' | 'player';
export type Payload = { id: number; refresh?: boolean; resume?: boolean; returning?: boolean; seerr?: boolean; universe?: boolean; connectSeerr?: boolean; choose?: boolean; item?: string; play?: PlayPayload };
/** go() opens another screen, back() is what the Back key means on this one. */
export type ViewProps = { active: boolean; payload: Payload; go(view: ViewName, p?: Omit<Payload, 'id'>): void; back(): void; sync(): void };

const handlers = new Map<string, (k: Key) => boolean>();
/** The shown screen gets every key. False from it on Back leaves the app. */
export function useKeys(name: ViewName, handle: (k: Key) => boolean) { handlers.set(name, handle); }
/** Screens the app starts on: true from one of these means Back leaves the app. Apple TV has to know before the key comes. */
export const firstScreen = new Map<ViewName, () => boolean>();
export const sendKey = (name: ViewName, k: Key) => handlers.get(name)?.(k) ?? false;
export function useActivate(p: ViewProps, start: () => void) { useEffect(() => { if (p.active) start(); }, [p.payload.id]); }
export type { VideoHandle };
