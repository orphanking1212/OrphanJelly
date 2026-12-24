import { useEffect, useState } from 'react';
import { useWindowDimensions, View } from 'react-native';
import { DetailsView } from './DetailsView';
import { HomeView } from './HomeView';
import { LoginView } from './LoginView';
import { PlayerView } from './PlayerView';
import { ProfilesView } from './ProfilesView';
import { SearchView } from './SearchView';
import { SettingsView } from './SettingsView';
import { api, get, loadSession, loggedIn, signedOut } from './api';
import { connect, disconnect, group, player, syncSend, type Message } from './live';
import { kids } from './kids';
import { asksBeforeClosing, closeApp } from './platform';
import { useRemote } from './remote';
import { start } from './storage';
import { Overlay, ask, overlay, overlayKey, screen, useModel } from './ui';
import { TICKS } from './util';
import { firstScreen, sendKey, type Payload, type ViewName } from './views';

const screens = { login: LoginView, profiles: ProfilesView, home: HomeView, search: SearchView, details: DetailsView, settings: SettingsView, player: PlayerView };
const names = Object.keys(screens) as ViewName[];

export function App() {
  const [ready, setReady] = useState(false);
  const { width, height } = useWindowDimensions();
  screen.k = Math.min(width / 1280, height / 720);
  useEffect(() => { start().catch((e: unknown) => console.warn('storage', e)).then(() => setReady(true)); }, []);
  return <View style={{ position: 'absolute', left: 0, top: 0, width, height, backgroundColor: '#000', overflow: 'hidden' }}>{ready ? <Frame /> : null}</View>;
}

function Frame() {
  const [m, redraw] = useModel(() => ({ view: '' as ViewName | '', ids: 0, payloads: {} as { [k in ViewName]?: Payload }, fromSearch: false, playFrom: 'home' as ViewName, live: '' }));
  overlay.redraw = redraw;

  function go(view: ViewName, p: Omit<Payload, 'id'> = {}) {
    if (view === 'home') m.fromSearch = false;
    if (view === 'details' && m.view === 'search') m.fromSearch = true;
    if (view === 'player' && p.play) {
      m.playFrom = p.play.from ?? 'home';
      const id = p.play.itemId;
      if (group.on && id && id !== group.item) { group.item = id; syncSend('SetNewQueue', { PlayingQueue: [id], PlayingItemPosition: 0, StartPositionTicks: p.play.startTicks ?? 0 }); }
    }
    m.view = view;
    m.payloads[view] = { ...p, id: ++m.ids };
    listen();
    redraw();
  }
  function back() {
    if (!loggedIn(loadSession())) return go('login');
    if (m.view === 'player') return m.playFrom === 'details' ? go('details', { returning: true }) : m.playFrom === 'search' ? go('search', { resume: true }) : go('home', { refresh: true });
    if (m.view === 'details' && m.fromSearch) return go('search', { resume: true });
    go('home', { refresh: m.view === 'details' });
  }

  // ---- phone and SyncPlay
  /** One line per sign-in, opened again when someone else signs in. */
  function listen() {
    const s = loadSession(), key = loggedIn(s) && m.view !== 'login' ? s.server + s.token : '';
    if (key === m.live) return;
    m.live = key;
    group.on = false;
    if (key) connect(onMessage); else disconnect();
  }
  function onMessage({ MessageType: type, Data: d }: Message) {
    if (type === 'Play') {
      const ids: string[] = d.ItemIds ?? [], at = d.StartIndex ?? 0;
      if (ids[at]) go('player', { play: { itemId: ids[at], startTicks: d.StartPositionTicks ?? 0, queue: ids.slice(at + 1).map((id) => ({ id, type: '' })) } });
    } else if (type === 'Playstate') { if (m.view === 'player') player.command?.(d.Command, (d.SeekPositionTicks ?? 0) / TICKS); }
    else if (type === 'SyncPlayCommand') { if (m.view === 'player') player.sync?.(d.Command, (d.PositionTicks ?? 0) / TICKS); }
    else if (type === 'SyncPlayGroupUpdate') {
      if (d.Type === 'GroupJoined') group.on = true;
      else if (d.Type === 'GroupLeft' || d.Type === 'NotInGroup') Object.assign(group, { on: false, item: '', entry: '' });
      else if (d.Type === 'PlayQueue') {
        const x = d.Data?.Playlist?.[d.Data.PlayingItemIndex];
        if (!x || x.PlaylistItemId === group.entry) return;
        group.entry = x.PlaylistItemId;
        if (x.ItemId === group.item && m.view === 'player') return;
        group.item = x.ItemId;
        go('player', { play: { itemId: x.ItemId, title: 'SyncPlay', startTicks: d.Data.StartPositionTicks } });
      }
      redraw();
    }
  }
  async function sync() {
    const r = await get('/SyncPlay/List');
    if (!r.ok) return ask('SyncPlay', `SyncPlay: ${r.error}`, ['Close'], () => {});
    const groups: { GroupId: string; GroupName: string }[] = r.data ?? [];
    const enter = async (path: string, body: object) => {
      Object.assign(group, { on: false, item: '', entry: '' });
      const a = await syncSend(path, body);
      if (a.ok) group.on = true; else ask('SyncPlay', `Could not join: ${a.error}`, ['Close'], () => {});
    };
    const options: [string, () => void][] = [
      ...groups.map((g): [string, () => void] => [`Join ${g.GroupName}`, () => enter('Join', { GroupId: g.GroupId })]),
      ['Create group', () => enter('New', { GroupName: `${loadSession().userName}'s group` })],
      ...(group.on ? [['Leave group', () => { api('POST', '/SyncPlay/Leave'); Object.assign(group, { on: false, item: '', entry: '' }); }] as [string, () => void]] : []),
      ['Close', () => {}],
    ];
    ask('SyncPlay', 'Watch together', options.map((o) => o[0]), (i) => options[i][1]());
  }

  useEffect(() => {
    signedOut.tell = () => { if (m.view !== 'login') go('login'); };
    if (!loggedIn(loadSession())) go('login');
    // Once the kids' profile is set up, every start asks who is watching.
    else if (kids.pin) go('profiles', { choose: true });
    else go('home', { refresh: true });
    return disconnect;
  }, []);
  const exit = () => { if (asksBeforeClosing) ask('OrphanJelly', 'Do you want to exit?', ['Exit', 'Stay'], (i) => { if (i === 0) closeApp(); }); else closeApp(); };
  useRemote((k) => overlayKey(k) || (m.view ? sendKey(m.view, k) : false), exit, () => !overlay.now && !!m.view && !!firstScreen.get(m.view)?.());

  return (
    <>
      {names.map((n) => {
        const Screen = screens[n], payload = m.payloads[n], active = m.view === n;
        return payload ? <View key={n} style={{ display: active ? 'flex' : 'none', position: 'absolute', left: 0, top: 0, right: 0, bottom: 0 }}><Screen active={active} payload={payload} go={go} back={back} sync={sync} /></View> : null;
      })}
      <Overlay />
    </>
  );
}
