# OrphanJelly

A Jellyfin client for phones, computers, TVs, Roku and Xbox, with direct
local-network playback to Roku channels (no Google Cast required).

**Want to install it? Go to the [step-by-step guides](docs/install/README.md): one for every device, written for beginners.**

## What's here

- Flutter app (`lib/`) targeting Android, desktop and mobile.
- `roku-build/` – standalone BrightScript Jellyfin channel for Roku with a
  direct-connection control bridge for the Flutter app. See
  [`roku-build/README.md`](roku-build/README.md) for features, sideloading and
  the bridge protocol.
- `tv/` – the same app as the Roku channel for LG, Samsung, Vega OS Fire TVs,
  Apple TV and web browsers (Hisense, Vizio, Xbox and more); see
  [`tv/README.md`](tv/README.md).
- `browser/` – the main app and the TV app for browsers and the Xbox, with an
  optional Docker helper that also connects Seerr.
- Older minimal Roku receiver reference in `roku/` (not the full channel).

## Flutter app

```bash
flutter pub get
flutter run
```

Checks:

```bash
flutter analyze
flutter test
```

### Casting / connecting to a Roku

Open a movie or episode and choose the Cast action. The app discovers Roku
devices on the local network over SSDP, launches the sideloaded OrphanJelly
channel with the stream URL over ECP, and controls playback through a local
HTTP bridge hosted by the app. If the bridge is not reachable, it falls back to
ECP input commands and media-player queries. See
[`roku-build/README.md`](roku-build/README.md#direct-connection-from-orphanjelly-no-casting)
for the full flow and protocol.

### Desktop shortcut

Extract the download where you want to keep it, then run `./add-shortcut.sh` on
Linux or double-click `Add shortcuts.cmd` on Windows. It puts OrphanJelly in the
app menu and on the desktop. Use `--remove` (Linux) or `/remove` (Windows) to
undo it.

### Playing on frames in Minecraft

With the Jellywater add-on for the [WaterFrames](https://github.com/SrRapero720/waterframes)
mod, open Settings > WaterFrames and enter the code the game shows (press J in
the game). While the game runs, titles and the player have a Send to WaterFrames
button.

## Roku channel

The full channel lives in [`roku-build/`](roku-build). It supports a three-step
setup (Jellyfin server connect, Jellyfin login or Quick Connect, optional
Overseerr/Jellyseerr/Seerr login), libraries, home rows, search, details,
playback, resume, favorites/watched, audio/subtitle tracks, progress reporting
and next episode. Build and sideload instructions are in
[`roku-build/README.md`](roku-build/README.md#sideloading).
