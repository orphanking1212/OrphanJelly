// Sets the version, the ID and the network rules in the generated Xcode project.
import { readFileSync, writeFileSync } from 'node:fs';
const [dir, version, id] = process.argv.slice(2);
const edit = (file, changes) => {
  let s = readFileSync(file, 'utf8');
  for (const [from, to] of changes) { if (!from.test(s)) throw new Error(`${file}: ${from} not found`); s = s.replace(from, to); }
  writeFileSync(file, s);
};
const [a, b, c] = version.split('.').map(Number);
edit(`${dir}/ios/OrphanJelly.xcodeproj/project.pbxproj`, [
  [/MARKETING_VERSION = [^;]*;/g, `MARKETING_VERSION = ${version};`],
  [/CURRENT_PROJECT_VERSION = [^;]*;/g, `CURRENT_PROJECT_VERSION = ${a * 10000 + b * 100 + c};`],
  [/PRODUCT_BUNDLE_IDENTIFIER = [^;]*;/g, `PRODUCT_BUNDLE_IDENTIFIER = "${id}";`],
]);
edit(`${dir}/ios/OrphanJelly/Info.plist`, [
  [/(<key>CFBundleDisplayName<\/key>\s*<string>)[^<]*/, '$1OrphanJelly'],
  // Home servers are often plain http, by name or by number.
  [/<key>NSAllowsArbitraryLoads<\/key>\s*<(true|false)\/>/, '<key>NSAllowsArbitraryLoads</key>\n\t\t<true/>'],
  [/<key>NSLocationWhenInUseUsageDescription<\/key>\s*<string><\/string>|<key>NSLocalNetworkUsageDescription<\/key>\s*<string>[^<]*<\/string>/, '<key>NSLocalNetworkUsageDescription</key>\n\t<string>Find and play from your Jellyfin server</string>'],
]);
