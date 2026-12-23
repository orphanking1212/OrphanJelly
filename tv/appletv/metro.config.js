const { getDefaultConfig, mergeConfig } = require('@react-native/metro-config');
const base = getDefaultConfig(__dirname);
// Files ending in .appletv are this system's own.
module.exports = mergeConfig(base, { resolver: { sourceExts: ['appletv.tsx', 'appletv.ts', ...base.resolver.sourceExts] } });
