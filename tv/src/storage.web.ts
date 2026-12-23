const prefix = 'oj.';
export const start = async () => {};
export const load = (key: string) => localStorage.getItem(prefix + key) ?? '';
export const save = (key: string, value: string) => localStorage.setItem(prefix + key, value);
