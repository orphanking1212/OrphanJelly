import { Platform } from 'react-native';
import { callServer, findSeerr, loadSeerr, loadSession, saveSeerr, saveSession, seerr, type Reply } from './api';
import { homeSeerr, homeServer, inBrowser } from './platform';
import { look } from './theme';
import { Box, Txt, typeText, useModel } from './ui';
import { looksLikeServer, normalizeServer, plainText } from './util';
import { firstScreen, useActivate, useKeys, type ViewProps } from './views';

type Method = 'jellyfin' | 'local' | 'apikey';
const methodName = { jellyfin: 'Jellyfin account', local: 'Local Seerr account', apikey: 'API key' };
/** Web apps on LG and Samsung TVs do not keep Seerr's sign-in cookie, so a password can't work there. */
const firstMethod: Method = Platform.OS === 'web' && !inBrowser ? 'apikey' : 'jellyfin';
const nextMethod: { [k in Method]: Method } = { jellyfin: 'local', local: 'apikey', apikey: 'jellyfin' };

export function LoginView(p: ViewProps) {
  const [m, redraw] = useModel(() => ({ step: 1, at: 0, status: '', busy: false, server: '', serverName: '', user: '', pass: '', visit: 0, secret: '', checking: false, method: firstMethod, sUrl: '', sUser: '', sPass: '', sKey: '' }));
  const say = (text: string) => { m.status = text; redraw(); };
  const step = (n: number) => { m.step = n; m.at = 0; };
  const stopQuick = () => { m.secret = ''; };

  useActivate(p, () => {
    const s = loadSession(), se = loadSeerr();
    Object.assign(m, { visit: m.visit + 1, busy: false, checking: false, secret: '', server: s.server || homeServer || 'http://', serverName: s.serverName, user: s.lastUser, pass: '', sUrl: se.url || homeSeerr, sUser: se.userName, sPass: '', sKey: se.apiKey, method: se.apiKey ? 'apikey' : firstMethod });
    if (p.payload.connectSeerr) { // from Settings, already signed in
      m.user = s.userName; m.sUser ||= s.userName;
      step(3);
      return say('Enter the address of your Seerr server, for example 192.168.1.10:5055.');
    }
    step(1);
    say('Select Server URL and press OK to type.');
  });

  /** One request at a time; an answer for a visit that ended is dropped. */
  async function wait(text: string, ask: Promise<Reply>): Promise<Reply | null> {
    const visit = m.visit;
    m.busy = true; say(text);
    const r = await ask;
    if (visit !== m.visit) return null;
    m.busy = false;
    return r;
  }

  async function connect() {
    m.server = normalizeServer(m.server);
    if (!looksLikeServer(m.server)) return say('Enter a full Jellyfin server URL, for example http://192.168.1.10:8096.');
    const r = await wait(`Connecting to ${m.server}...`, callServer(m.server, '', 'GET', '/System/Info/Public'));
    if (!r) return;
    if (!r.ok) return say(`Could not connect: ${r.error}`);
    if (!r.data?.Version) return say('That address did not respond like a Jellyfin server.');
    m.serverName = r.data.ServerName ?? '';
    saveSession({ server: m.server, serverName: m.serverName });
    step(2);
    say(`Connected to ${m.serverName || m.server}. Sign in with your Jellyfin account or Quick Connect.`);
  }

  function signedIn(r: Reply) {
    const token = r.data?.AccessToken, user = r.data?.User;
    if (!token || !user?.Id) return say('The server did not return a valid session.');
    stopQuick();
    m.user = user.Name; m.pass = '';
    saveSession({ server: m.server, serverName: m.serverName, token, userId: user.Id, userName: user.Name });
    if (!m.sUser) m.sUser = user.Name;
    step(3);
    say(`Signed in as ${user.Name}. Seerr is optional: connect it or choose Skip for now.`);
  }

  async function signIn() {
    if (!m.user.trim()) return say('Enter your Jellyfin username.');
    const r = await wait(`Signing in as ${m.user}...`, callServer(m.server, '', 'POST', '/Users/AuthenticateByName', undefined, { Username: m.user, Pw: m.pass }));
    if (r) r.ok ? signedIn(r) : say(`Sign in failed: ${r.error}`);
  }

  async function quickConnect() {
    const r = await wait('Requesting a Quick Connect code...', callServer(m.server, '', 'POST', '/QuickConnect/Initiate'));
    if (!r) return;
    if (!r.ok) return say(`Quick Connect: ${r.error}`);
    const { Secret: secret, Code: code } = r.data ?? {};
    if (!secret || !code) return say('Quick Connect is not available on this server.');
    m.secret = secret;
    say(`Quick Connect code: ${code}. Open ${m.server}/quickconnect on another device and enter this code. Waiting...`);
    const visit = m.visit, mine = () => visit === m.visit && m.secret === secret;
    while (mine()) {
      await new Promise((done) => setTimeout(done, 3000));
      if (!mine() || m.busy) continue;
      const c = await callServer(m.server, '', 'GET', '/QuickConnect/Connect', { secret });
      if (!mine()) return;
      if (!c.ok && c.status) { stopQuick(); return say(`Quick Connect: ${c.error}`); }
      if (!c.data?.Authenticated) continue;
      const a = await wait('Quick Connect approved. Signing in...', callServer(m.server, '', 'POST', '/Users/AuthenticateWithQuickConnect', undefined, { Secret: secret }));
      stopQuick();
      if (a) a.ok ? signedIn(a) : say(`Quick Connect sign in failed: ${a.error}`);
      return;
    }
  }

  async function accountHelp() {
    say('Ask the owner of this server for an account. The OrphanJelly phone or desktop app can write the request: choose Request an account there.');
    const visit = m.visit, r = await callServer(m.server, '', 'GET', '/Branding/Configuration');
    const text = plainText(r.data?.LoginDisclaimer ?? '');
    if (text && visit === m.visit && m.step === 2) say(`From this server: ${text}`);
  }

  async function connectSeerr() {
    const key = m.method === 'apikey';
    if (!looksLikeServer(normalizeServer(m.sUrl))) return say('Enter a Seerr server URL first, or choose Skip for now.');
    if (key && !m.sKey) return say('Enter your Seerr API key.');
    if (!key && !m.sUser) return say(m.method === 'local' ? 'Enter your Seerr account email.' : 'Enter your Jellyfin username for Seerr.');
    if (!key && !m.sPass) return say('Enter your Seerr password.');
    let url = '';
    const up = await wait(`Looking for Seerr at ${m.sUrl}...`, findSeerr(m.sUrl).then((f) => { url = f.url; return f.reply; }));
    if (!up) return;
    if (!up.ok) return say(inBrowser && !up.status ? 'Could not reach Seerr. A browser needs the OrphanJelly helper for this; its guide shows how to add Seerr.' : `Could not reach Seerr: ${up.error}`);
    m.sUrl = url;
    const to = { url, apiKey: key ? m.sKey : '', signedIn: '', userName: '' };
    if (!key) {
      const body = m.method === 'local' ? { email: m.sUser, password: m.sPass } : { username: m.sUser, email: m.sUser, password: m.sPass };
      const r = await wait('Signing in to Seerr...', seerr(to, 'POST', `/api/v1/auth/${m.method}`, undefined, body));
      if (!r) return;
      if (!r.ok) return say(`Seerr sign-in failed: ${r.error}`);
    }
    const me = await wait(key ? 'Verifying Seerr API key...' : 'Checking the sign-in...', seerr(to, 'GET', '/api/v1/auth/me'));
    if (!me) return;
    if (!me.ok) return say(key ? `Seerr API key check failed: ${me.error}` : 'Seerr accepted the password, but this TV did not keep the sign-in. Use the API key method instead.');
    const d = me.data ?? {};
    saveSeerr({ ...to, signedIn: key ? '' : 'yes', userName: d.displayName || d.username || d.jellyfinUsername || d.plexUsername || d.email || (key ? 'API key' : m.sUser) });
    m.sPass = '';
    finish();
  }
  const finish = () => { m.visit++; stopQuick(); p.go('profiles', { choose: true }); };

  const field = (title: string, value: string, hint: string, set: (v: string) => void, secret = false) => () =>
    typeText(title, value, hint, (v) => { if (v !== null) set(secret ? v : v.trim()); redraw(); }, secret);
  const set = (v: string) => v ? '(set)' : '(not set)';
  const key = m.method === 'apikey';
  const rows: [string, () => void][] = m.step === 1 ? [
    [`Server URL: ${m.server || '(not set)'}`, field('Jellyfin server URL', m.server, 'Enter the full address, for example http://192.168.1.10:8096', (v) => { m.server = v; m.status = 'Server address updated. Choose Connect to continue.'; })],
    ['Connect', connect],
  ] : m.step === 2 ? [
    [`Username: ${m.user || '(not set)'}`, field('Jellyfin username', m.user, 'Enter your Jellyfin username', (v) => { m.user = v; m.status = 'Username updated.'; })],
    [`Password: ${set(m.pass)}`, field('Jellyfin password', m.pass, 'Enter your Jellyfin password', (v) => { m.pass = v; m.status = 'Password updated in memory for this sign-in.'; }, true)],
    ['Sign In', signIn], ['Quick Connect', quickConnect],
    ['Change Server', changeServer], ['No account?', accountHelp],
  ] : [
    [`Seerr URL: ${m.sUrl || '(not set)'}`, field('Seerr server URL', m.sUrl, 'Any address works, for example 192.168.1.10:5055 or seerr.example.com', (v) => { m.sUrl = v; m.status = 'Seerr URL updated.'; })],
    [`Method: ${methodName[m.method]}  (OK to change)`, () => { m.method = nextMethod[m.method]; say(`Seerr sign-in method: ${methodName[m.method]}`); }],
    ...(key ? [[`API key: ${m.sKey ? `(set, ${m.sKey.length} characters)` : '(not set)'}`, field('Seerr API key', m.sKey, 'Enter your Seerr API key', (v) => { m.sKey = v.trim(); m.status = 'Seerr API key updated.'; }, true)] as [string, () => void]] : [
      [`Seerr username/email: ${m.sUser || '(not set)'}`, field('Seerr username or email', m.sUser, 'Enter your Jellyfin username or Seerr email', (v) => { m.sUser = v; m.status = 'Seerr username updated.'; })],
      [`Seerr password: ${set(m.sPass)}`, field('Seerr password', m.sPass, 'Enter your Seerr or Jellyfin password', (v) => { m.sPass = v; m.status = 'Seerr password updated in memory for this sign-in.'; }, true)],
    ] as [string, () => void][]),
    ['Connect Seerr', connectSeerr], ['Skip for now', finish],
  ];
  function changeServer() { stopQuick(); step(1); say('Update the server URL if needed, then choose Connect.'); }

  firstScreen.set('login', () => m.step === 1 && !m.busy);
  useKeys('login', (k) => {
    if (k === 'up') m.at = Math.max(0, m.at - 1);
    else if (k === 'down') m.at = Math.min(rows.length - 1, m.at + 1);
    else if (k === 'ok') { if (m.busy) m.status = 'Please wait for the current request to finish...'; else rows[m.at][1](); }
    else if (k === 'back') {
      if (m.busy) return true;
      if (m.step === 1) return false;
      if (m.step === 2) changeServer(); else finish();
      return true;
    } else return false;
    redraw();
    return true;
  });

  const l = look(), name = m.serverName || m.server;
  const [title, sub, info] = m.step === 1 ? ['Connect to Jellyfin', 'Enter your Jellyfin server address and test the connection.', m.serverName ? `Last connected: ${m.serverName}` : 'Example: http://192.168.1.10:8096']
    : m.step === 2 ? ['Sign in to Jellyfin', `Sign in to ${name}`, m.server] : ['Connect Seerr (optional)', 'Optional: link Overseerr, Jellyseerr or Seerr.', `Jellyfin: ${name}  (signed in as ${m.user || 'user'})`];
  return (
    <>
      <Box w={1280} h={720} c={l.bg} />
      <Box x={100} y={40} w={1080} h={640} c={l.card} />
      <Txt x={150} y={72} w={980} s="large" b c={l.text}>{title}</Txt>
      <Txt x={150} y={128} w={980} b c={l.accent}>{`Step ${m.step} of 3`}</Txt>
      <Txt x={150} y={160} w={980} s="medium" c={l.text}>{sub}</Txt>
      <Txt x={150} y={204} w={980} c={l.muted}>{info}</Txt>
      <Box x={150} y={252 + m.at * 52} w={980} h={48} c="#3A3356" />
      {rows.map(([label], i) => <Txt key={i} x={160} y={254 + i * 52} w={960} h={44} s="medium" mid c={i === m.at ? '#B9A7FF' : l.text}>{label}</Txt>)}
      <Txt x={150} y={576} w={980} lines={3} c={l.accent}>{m.status}</Txt>
    </>
  );
}
