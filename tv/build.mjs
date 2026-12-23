// Makes dist/lg, dist/samsung, dist/browser, and the pages for TV makers' stores: dist/titan, dist/vidaa and dist/vizio. Fire TV is built by Amazon's tools from the same src (see README.md).
import { build } from 'esbuild';
import { copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
const { version } = JSON.parse(readFileSync('package.json', 'utf8'));
const html = '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>OrphanJelly</title><link rel="icon" href="icon.png"><style>html,body,#root{margin:0;height:100%;background:#000;overflow:hidden}</style></head><body><div id="root"></div><script src="app.js"></script></body></html>';
for (const [out, target] of [['lg', 'chrome68'], ['samsung', 'chrome69'], ['browser', 'es2016'], ['titan', 'chrome84'], ['vidaa', 'es2016'], ['vizio', 'es2016']]) {
  rmSync(`dist/${out}`, { recursive: true, force: true });
  mkdirSync(`dist/${out}`, { recursive: true });
  const r = await build({ entryPoints: ['src/index.web.tsx'], outfile: `dist/${out}/app.js`, bundle: true, minify: true, format: 'iife', target, jsx: 'automatic',
    alias: { 'react-native': 'react-native-web' }, resolveExtensions: ['.web.tsx', '.web.ts', '.tsx', '.ts', '.mjs', '.js'], loader: { '.jpg': 'file', '.png': 'file' }, assetNames: '[name]',
    define: { 'process.env.NODE_ENV': '"production"', global: 'window', MAKER: JSON.stringify(['titan', 'vidaa', 'vizio'].includes(out) ? out : '') }, metafile: true });
  writeFileSync(`dist/${out}/index.html`, html);
  copyFileSync('web/icon.png', `dist/${out}/icon.png`);
  console.log(out, Math.round(Object.values(r.metafile.outputs).reduce((n, o) => n + o.bytes, 0) / 1024) + ' KB');
}
writeFileSync('dist/lg/appinfo.json', JSON.stringify({ id: 'io.github.orphanking1212.orphanjelly.tv', version, vendor: 'OrphanKing', type: 'web', main: 'index.html', title: 'OrphanJelly', icon: 'icon.png', largeIcon: 'icon.png', resolution: '1920x1080', disableBackHistoryAPI: true }, null, 2));
writeFileSync('dist/samsung/config.xml', readFileSync('web/config.xml', 'utf8').replace('VERSION', version));
