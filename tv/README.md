# OrphanJelly for LG, Samsung and Fire TV (Vega OS)

One app for three TV systems. It follows the Roku channel in [`roku-build/`](../roku-build) screen by screen.
Older Fire TVs (Fire OS) run Android: use the Android download for those.

All of this was tested on the makers' virtual TVs (LG 22 and 26, Samsung, Fire TV), not yet on real ones. 4K, HDR and surround sound are untested.

## Installing

None of these are in a TV store, so each TV needs its maker's developer mode.

**LG**: turn on Developer Mode with LG's Developer Mode app, then with [LG's command line tools](https://webostv.developer.lge.com/develop/tools/cli-installation) run `ares-setup-device` once and `ares-install OrphanJelly-v1.0.0-LG.ipk`.

**Samsung**: Samsung TVs only take apps signed with *your own* Samsung certificate, so the download is unsigned. In Tizen Studio, make a Samsung certificate for your TV in the Certificate Manager, then
`tizen package -t wgt -s <your profile> -- OrphanJelly-v1.0.0-Samsung-UNSIGNED.wgt` and `tizen install -n OrphanJelly-v1.0.0-Samsung-UNSIGNED.wgt`.

**Fire TV with Vega OS**: needs Amazon's [Vega SDK](https://developer.amazon.com/docs/vega/latest/run-apps.html) and a free Amazon developer account. Turn on Developer Mode as described there, then
`vega device install-app --packagePath OrphanJelly-v1.0.0-FireTV-VegaOS.vpkg`.

## Good to know

- Seerr: on LG and Samsung, use Seerr's API key. Those TVs do not keep a password sign-in.
- Fire TV plays H.264 MP4 files as they are; the server converts everything else.
- The Roku remote's `*` key is missing on other remotes: press Right on an episode for its details.

## Building

- `npm install`, `npm test`, `npx tsc --noEmit`
- `node build.mjs` makes `dist/lg` and `dist/samsung`. Package LG with `ares-package dist/lg`.
- Fire TV: copy `src/` and the contents of `vega/` into one folder, `npm install`, then `npx react-native build-vega --build-type Release`. Real devices use the `armv7` package.

Files ending in `.web` are for LG and Samsung, `.kepler` for Fire TV.
