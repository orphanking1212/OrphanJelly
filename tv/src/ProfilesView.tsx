import { loadSession } from './api';
import { kids, kidsAges } from './kids';
import { choosePin, withPin } from './pin';
import { look } from './theme';
import { Backdrop, Box, Letter, Txt, useModel } from './ui';
import { firstScreen, useActivate, useKeys, type ViewProps } from './views';

/** After signing in, and at every start once there is a PIN: the grown-up's profile or the kids'. */
export function ProfilesView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ at: 0 }));
  useActivate(p, () => { m.at = kids.on ? 1 : 0; redraw(); });
  const enter = (forKids: boolean) => { kids.on = forKids; p.go('home', { refresh: true }); };

  // The first screen of a start has nothing behind it.
  firstScreen.set('profiles', () => !!p.payload.choose);
  useKeys('profiles', (k) => {
    if (k === 'back') { if (p.payload.choose) return false; p.back(); return true; }
    if (k === 'left') m.at = 0;
    else if (k === 'right') m.at = 1;
    else if (k === 'ok') { if (m.at === 1) { if (kids.pin) enter(true); else choosePin(() => enter(true)); } else if (kids.on) withPin(() => enter(false)); else enter(false); }
    else return false;
    redraw();
    return true;
  });

  const l = look(), name = loadSession().userName || 'Me', limit = (kidsAges.find(([a]) => a === kids.age) ?? kidsAges[2])[1];
  const tiles = [{ name, sign: name[0].toUpperCase(), sub: kids.on ? 'Asks for the PIN' : 'Everything', c: l.accent, on: l.bg }, { name: 'Kids', sign: 'K', sub: `Titles for ${limit}`.replace('for up', 'up'), c: '#FBBF24', on: '#1F1300' }];
  return (
    <>
      <Backdrop />
      <Txt x={40} y={110} w={1200} h={50} s="large" b align="center" c={l.head}>{"Who's watching?"}</Txt>
      {tiles.map((t, i) => { const x = 380 + i * 290, on = i === m.at; return (
        <Box key={i} x={x} y={220}>
          {on && <Box x={-6} y={-6} w={242} h={242} r={26} c={l.text} />}
          <Box w={230} h={230} r={20} c={t.c}><Letter w={230} h={230} size={110} c={t.on}>{t.sign}</Letter></Box>
          <Txt y={252} w={230} s="medium" b align="center" c={on ? l.text : l.muted}>{t.name}</Txt>
          <Txt x={-20} y={290} w={270} s="smallest" align="center" c={l.muted}>{t.sub}</Txt>
        </Box>); })}
    </>
  );
}
