# Titan OS, VIDAA and Vizio

OrphanJelly is ready for these TVs, but **you cannot install it on them yourself yet**. Their makers decide which apps appear. Until one of them adds OrphanJelly, use the [browser version](install/browser.md) if your TV has a web browser. Vizio TVs may not have one.

| System | On | What is missing |
| --- | --- | --- |
| Titan OS | Philips and others | An agreement with Titan OS, then their test of 2 to 4 weeks |
| VIDAA | Hisense, Toshiba and others | An agreement with VIDAA |
| SmartCast | Vizio | Registration with Vizio |

## For TV makers

You are welcome to offer OrphanJelly. It is free, open source (GPL-3.0), has no ads, no tracking and no account of its own. It only talks to the Jellyfin server its user enters.

**What it is:** one HTML5 page per system, about 1.3 MB, for 720p and 1080p. `tv/makers.sh` makes a folder for each, with icons and screenshots.

| | Titan OS | VIDAA | Vizio |
| --- | --- | --- | --- |
| Oldest browser engine | Chromium 84 | ES2016 | ES2016 |
| Back on the home screen | asks "Do you want to exit?", then closes | closes | closes |
| Closes with | `SmartTvA_API.exit()`, else `window.close()` | `window.close()` | `VIZIO.exitApplication()` |
| Video | MP4 and HLS (H.264, AAC) | same | same |

- **To test it** you need a Jellyfin server. [jellyfin.org](https://jellyfin.org) explains how to set one up in a few minutes.
- **Hosting:** most people's Jellyfin has a plain `http` address at home. A page opened from `https` may not talk to it, so the app has to be hosted on `http` or packaged on the TV.
- **Not included yet:** Vizio's spoken menus and caption settings, which its certification asks for.

**State:** each version was tested in Chrome posing as the TV: sign-in, home, control from another device, two kinds of video, Back and closing. None has run on a real TV. The VIDAA version follows general web standards, because VIDAA's developer guide is not publicly reachable.

Questions: [open an issue](https://github.com/orphanking1212/OrphanJelly/issues).
