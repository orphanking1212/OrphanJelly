import AsyncStorage from '@amazon-devices/react-native-async-storage__async-storage';

// Amazon's storage answers later, the app wants answers now: read everything once at the start.
const prefix = 'oj.';
const cache = new Map<string, string>();
export async function start() {
  const keys = (await AsyncStorage.getAllKeys()).filter((k: string) => k.startsWith(prefix));
  for (const [k, v] of await AsyncStorage.multiGet(keys)) if (v != null) cache.set(k, v);
}
export const load = (key: string) => cache.get(prefix + key) ?? '';
export function save(key: string, value: string) {
  cache.set(prefix + key, value);
  AsyncStorage.setItem(prefix + key, value).catch((e: unknown) => console.warn('storage', e));
}
