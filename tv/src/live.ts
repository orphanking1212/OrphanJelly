import { api, loadSession, loggedIn, makeUrl } from './api';
import { deviceId } from './util';

/** The open line to the server: play and pause sent from a phone, and SyncPlay. */
export type Message = { MessageType: string; Data: any };
let socket: WebSocket | undefined, turn = 0, alive: ReturnType<typeof setInterval> | undefined;

export function disconnect() { turn++; clearInterval(alive); socket?.close(); socket = undefined; }

export function connect(onMessage: (m: Message) => void) {
  disconnect();
  const mine = turn, s = loadSession();
  if (!loggedIn(s)) return;
  const ws = new WebSocket(makeUrl(s.server, '/socket', { ApiKey: s.token, deviceId: deviceId() }).replace(/^http/i, 'ws'));
  socket = ws;
  ws.onopen = () => {
    if (mine !== turn) return;
    api('POST', '/Sessions/Capabilities/Full', undefined, { PlayableMediaTypes: ['Video'], SupportedCommands: ['PlayState'], SupportsMediaControl: true });
    alive = setInterval(() => { if (ws.readyState === 1) ws.send(JSON.stringify({ MessageType: 'KeepAlive' })); }, 25000);
  };
  ws.onmessage = (e) => { if (mine !== turn) return; let m: Message; try { m = JSON.parse(String(e.data)); } catch { return; } onMessage(m); };
  // Keep trying for as long as this sign-in is current.
  ws.onclose = () => { if (mine !== turn) return; clearInterval(alive); setTimeout(() => { if (mine === turn) connect(onMessage); }, 5000); };
}

/** Filled by the player while it is open. */
export const player: { command?: (name: string, seconds: number) => void; sync?: (name: string, seconds: number) => void } = {};
export const group = { on: false, item: '', entry: '' };
export const syncSend = (path: string, body: object) => api('POST', `/SyncPlay/${path}`, undefined, body);
