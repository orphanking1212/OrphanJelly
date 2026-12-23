import { VERSION, clearSession, loadSeerr, loadSession, saveSeerr, seerrConnected } from './api';
import { deviceName } from './platform';
import { changeRain, changeTheme, look, matrixTheme, rainIndex, rainNames, themeIndex, themes } from './theme';
import { Backdrop, Txt, useModel } from './ui';
import { useActivate, useKeys, type ViewProps } from './views';

export function SettingsView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ at: 0 }));
  useActivate(p, () => { m.at = 0; redraw(); });
  const s = loadSession(), se = loadSeerr();
  const seerrLine = !se.url ? 'Seerr: not connected' : !seerrConnected(se) ? `Seerr: ${se.url} (not signed in)` : `Seerr: ${se.url}${se.userName ? ` (signed in as ${se.userName})` : ''}`;
  const rows: [string, string][] = [
    [`Theme:  <  ${themes[themeIndex()].n}  >`, 'theme'],
    ...(themeIndex() === matrixTheme ? [[`Rain colors:  <  ${rainNames[rainIndex()]}  >`, 'rain'] as [string, string]] : []),
    ['Sign Out', 'signOut'],
    [seerrConnected(se) ? 'Change Seerr' : 'Connect Seerr (optional)', 'seerr'],
    ...(se.url ? [['Disconnect Seerr', 'clearSeerr'] as [string, string]] : []),
    ['Back', 'back'],
  ];
  const at = Math.min(m.at, rows.length - 1);

  useKeys('settings', (k) => {
    const action = rows[at][1], turn = action === 'theme' ? changeTheme : action === 'rain' ? changeRain : undefined;
    if (k === 'back') p.back();
    else if (k === 'up') m.at = Math.max(0, at - 1);
    else if (k === 'down') m.at = Math.min(rows.length - 1, at + 1);
    else if (k === 'left') turn?.(-1);
    else if (k === 'right') turn?.(1);
    else if (k === 'ok') {
      if (turn) turn(1);
      else if (action === 'signOut') { clearSession(); p.go('login'); }
      else if (action === 'seerr') p.go('login', { connectSeerr: true });
      else if (action === 'clearSeerr') { saveSeerr({ url: '', apiKey: '', signedIn: '', userName: '' }); m.at = 0; }
      else p.back();
    } else return false;
    redraw();
    return true;
  });

  const l = look();
  return (
    <>
      <Backdrop />
      <Txt x={120} y={54} w={1040} s="large" b c={l.head}>Settings</Txt>
      <Txt x={120} y={132} w={1040} lines={3} s="medium" c={l.text}>{`Signed in as ${s.userName || '(unknown user)'}\nServer: ${s.server}\n${seerrLine}`}</Txt>
      <Txt x={120} y={252} w={1040} lines={3} c={l.muted}>{`OrphanJelly for ${deviceName} ${VERSION}\nThe OrphanJelly phone or desktop app can play videos here over your home network.\nWhile a video plays, press Down for audio, subtitles and video options.`}</Txt>
      {rows.map(([label], i) => <Txt key={label} x={120} y={376 + i * 56} w={1040} h={50} s="medium" mid b={i === at} c={i === at ? l.accent : l.text}>{label}</Txt>)}
    </>
  );
}
