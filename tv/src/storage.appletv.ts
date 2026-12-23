import { Settings } from 'react-native';

// Apple's own settings store: it answers at once and survives a restart.
const prefix = 'oj.';
export const start = async () => {};
export const load = (key: string) => { const v = Settings.get(prefix + key); return v == null ? '' : String(v); };
export const save = (key: string, value: string) => Settings.set({ [prefix + key]: value });
