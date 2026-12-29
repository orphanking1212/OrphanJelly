# OrphanJelly for TVs and other systems

One app for LG, Samsung, Fire TV (Vega OS), Apple TV and web browsers. It follows the Roku channel in [`roku-build/`](../roku-build) screen by screen.

**Installing: see the [step-by-step guides](../docs/install/README.md), one for every device.**

All of this was tested on virtual devices, not yet on real ones. 4K, HDR and surround sound are untested.

## Good to know

- Seerr: on LG and Samsung, use Seerr's API key. Those TVs do not keep a password sign-in. In the browser version, Seerr needs the [helper](../docs/install/browser.md).
- Fire TV plays H.264 MP4 files as they are; the server converts everything else.
- OK on an episode plays it. The Roku remote's `*` key is missing on some remotes: press Up from an episode and choose the ⓘ button for its own page, with audio and subtitles.

## Building

- `npm install`, `npm test`, `npx tsc --noEmit`
- `../browser/build.sh` makes the whole browser download: this app, the main app and the helper.
- `node build.mjs` makes `dist/lg`, `dist/samsung` and `dist/browser`. Package LG with `ares-package dist/lg`.
- Fire TV: copy `src/` and the contents of `vega/` into one folder, `npm install`, then `npx react-native build-vega --build-type Release`. Real devices use the `armv7` package.
- Apple TV: `appletv/build.sh simulator` or `appletv/build.sh device` on a Mac with Xcode and CocoaPods.

Files ending in `.web` are for LG, Samsung and browsers, `.kepler` for Fire TV, `.appletv` for Apple TV.
