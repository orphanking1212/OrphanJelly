# OrphanJelly for TVs and other systems

One app for LG, Samsung, Fire TV (Vega OS), Apple TV and web browsers. It follows the Roku channel in [`roku-build/`](../roku-build) screen by screen.

| Device | Use |
| --- | --- |
| Android phones, GrapheneOS and other phones without Google | the Android file |
| Google TV, Android TV, older Fire TVs (Fire OS) | the Android file |
| Hisense (VIDAA), Vizio, Philips, Xbox, Chromebook, anything with a web browser | the browser version |
| LG, Samsung | their own file, or the browser version without any developer mode |
| Fire TV with Vega OS, Apple TV | their own file |
| Raspberry Pi and other 64-bit ARM computers with Linux | the RaspberryPi-ARM64 file |

All of this was tested on virtual devices, not yet on real ones. 4K, HDR and surround sound are untested.

## Installing

Replace `VERSION` with the version you downloaded, for example `v1.0.1`.

**Browser version**: unpack `OrphanJelly-VERSION-Browser-Hisense-Vizio-Xbox.zip` and put the `orphanjelly` folder into the web folder of your Jellyfin server: `/usr/share/jellyfin/web/` on Linux, `C:\Program Files\Jellyfin\Server\jellyfin-web\` on Windows. With Docker, mount it at `/jellyfin/jellyfin-web/orphanjelly`. Then open `http://YOUR-SERVER:8096/web/orphanjelly/index.html` on the TV and save it as a favourite. A Jellyfin update can remove the folder; with Docker it stays.
The remote, a keyboard and a game controller all work. With a mouse or a finger, buttons appear in the corner.

**GrapheneOS**: install the Android file as usual. It has no Google parts and needs no Google Play. Leave its Network permission on.

**Raspberry Pi and other ARM computers**: `sudo apt install libmpv2 libgtk-3-0 libsecret-1-0`, unpack the file, then run `./orphanjelly`, or `./add-shortcut.sh` for a shortcut.

**Apple TV**: Apple only takes signed apps, so the download is unsigned. On a Mac, sign and install it with your own Apple account, or build it with `appletv/build.sh` and run it from Xcode. With a free account it has to be signed again every 7 days.

**LG**: turn on Developer Mode with LG's Developer Mode app, then with [LG's command line tools](https://webostv.developer.lge.com/develop/tools/cli-installation) run `ares-setup-device` once and `ares-install OrphanJelly-VERSION-LG.ipk`.

**Samsung**: Samsung TVs only take apps signed with *your own* Samsung certificate, so the download is unsigned. In Tizen Studio, make a Samsung certificate for your TV in the Certificate Manager, then
`tizen package -t wgt -s <your profile> -- OrphanJelly-VERSION-Samsung-UNSIGNED.wgt` and `tizen install -n OrphanJelly-VERSION-Samsung-UNSIGNED.wgt`.

**Fire TV with Vega OS**: needs Amazon's [Vega SDK](https://developer.amazon.com/docs/vega/latest/run-apps.html) and a free Amazon developer account. Turn on Developer Mode as described there, then
`vega device install-app --packagePath OrphanJelly-VERSION-FireTV-VegaOS.vpkg`.

## Good to know

- Seerr: on LG and Samsung, use Seerr's API key. Those TVs do not keep a password sign-in. In the browser version, Seerr only works when it has the same address as Jellyfin.
- Fire TV plays H.264 MP4 files as they are; the server converts everything else.
- The Roku remote's `*` key is missing on other remotes: press Right on an episode for its details.

## Building

- `npm install`, `npm test`, `npx tsc --noEmit`
- `node build.mjs` makes `dist/lg`, `dist/samsung` and `dist/browser`. Package LG with `ares-package dist/lg`.
- Fire TV: copy `src/` and the contents of `vega/` into one folder, `npm install`, then `npx react-native build-vega --build-type Release`. Real devices use the `armv7` package.
- Apple TV: `appletv/build.sh simulator` or `appletv/build.sh device` on a Mac with Xcode and CocoaPods.

Files ending in `.web` are for LG, Samsung and browsers, `.kepler` for Fire TV, `.appletv` for Apple TV.
