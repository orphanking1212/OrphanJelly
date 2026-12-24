import { passwordIs } from './api';
import { kids } from './kids';
import { ask, askPinPad, typeText } from './ui';

let misses = 0, closedUntil = 0;

/** Runs then() once the parents' PIN, or their Jellyfin password, was right. */
export function withPin(then: () => void) {
  if (!kids.pin) return then();
  const wait = Math.ceil((closedUntil - Date.now()) / 1000);
  if (wait > 0) return ask('Kids mode', `Too many tries. Wait ${wait} seconds.`, ['Close'], () => {});
  askPinPad('PIN for parents', 'Kids mode is on.', (pin) => {
    if (pin === kids.pin) { misses = 0; return then(); }
    if (++misses % 5 === 0) closedUntil = Date.now() + 60000;
    ask('Kids mode', 'Wrong PIN.', ['Try again', 'Forgot the PIN?', 'Cancel'], (i) => {
      if (i === 0) withPin(then);
      if (i === 1) typeText('Jellyfin password', '', 'The password of the account that is signed in on this TV.', async (text) => {
        if (text === null) return;
        if (!text || !(await passwordIs(text))) return ask('Kids mode', 'That did not work.', ['Close'], () => {});
        kids.on = false; kids.pin = ''; misses = 0;
        then();
      }, true);
    });
  });
}

/** A new PIN, typed twice. */
export function choosePin(then: () => void) {
  askPinPad('Choose a PIN for parents', 'Four digits. You need them to leave kids mode.', (first) =>
    askPinPad('Type the PIN again', '', (second) => {
      if (first !== second) return ask('Kids mode', 'Those were two different PINs.', ['Try again', 'Cancel'], (i) => { if (i === 0) choosePin(then); });
      kids.pin = first;
      then();
    }));
}
