# Installing OrphanJelly

Find your device, open its guide, follow the steps from top to bottom. No experience needed.

All downloads are on the [releases page](https://github.com/orphanking1212/OrphanJelly/releases/latest), under **Assets**.

| Your device | Download the file with this in its name | Guide | How hard? |
| --- | --- | --- | --- |
| Android phone or tablet, GrapheneOS | `Android-and-FireTV.apk` | [Android](android.md) | Easy |
| Google TV, Android TV, older Fire TV (Fire OS) | `Android-and-FireTV.apk` | [Android TV and Fire TV](android-tv.md) | Easy |
| Windows PC | `Windows.zip` | [Windows](windows.md) | Easy |
| Linux PC, Steam Deck | `Linux-x64.tar.gz` | [Linux](linux.md) | Easy |
| Raspberry Pi, ARM computer | `RaspberryPi-ARM64.tar.gz` | [Raspberry Pi](raspberry-pi.md) | Easy |
| Mac | `Mac-unsigned.zip` | [Mac](mac.md) | Easy |
| Xbox, in its browser | `Browser` | [Xbox and browsers](browser.md) | Medium, once |
| Xbox, as its own app | `Xbox-app.zip` | [Xbox app](xbox.md) | Hard |
| Chromebook, or a TV with a web browser (many Hisense, Philips and Panasonic models) | `Browser` | [Xbox and browsers](browser.md) | Medium, once |
| Roku | `Roku.zip` | [Roku](roku.md) | Medium |
| LG TV | `LG.ipk` | [LG](lg.md) | Medium |
| New Fire TV with Vega OS | `FireTV-VegaOS.vpkg` | [Fire TV with Vega OS](fire-tv-vega.md) | Hard |
| Samsung TV | `Samsung-UNSIGNED.wgt` | [Samsung](samsung.md) | Hard |
| iPhone, iPad | `iOS-UNSIGNED.ipa` | [iPhone and iPad](iphone.md) | Medium |
| Apple TV | `AppleTV-UNSIGNED.ipa` | [Apple TV](apple-tv.md) | Hard |

The file with `TV-makers` in its name is [for TV makers](../tv-makers.md). You cannot install it yourself.

**Shortcut for Samsung and LG owners:** the [browser version](browser.md) works without any developer mode. If you are new to this, start there.

Then:

- [First start: connecting to Jellyfin](first-start.md)
- [Kids mode: a profile for children](kids.md)
- [Seerr: requesting movies and shows](seerr.md) (optional)

## Before you start

You need a **Jellyfin server** that already works, and its **address**. That is what you type into a web browser to open Jellyfin, for example `http://192.168.1.10:8096`.

Do not use `localhost`. It means "this device", so on a TV it points to the TV.

To find your server's address on the server itself:

- Windows: open Command Prompt, type `ipconfig`, look for **IPv4 Address**.
- Linux: open a terminal, type `hostname -I`, take the first number.
- Mac: System Settings > Wi-Fi or Network > Details.

Then add `http://` in front and `:8096` behind.

## What has been tested

See [the main page](../../README.md#how-well-tested-is-it). If something is wrong on your device, please [open an issue](https://github.com/orphanking1212/OrphanJelly/issues) and say which model you have.

## Please note

OrphanJelly is only a player and comes with no films or shows. Its names are just creative expression: [we do not endorse or recommend piracy](../../README.md#about-the-name-and-piracy).
