<div align="center">

<img src="web/icons/Icon-192.png" width="96" alt="">

# OrphanJelly

**Your own movies and shows, on every screen you have.**<br>
A free player for [Jellyfin](https://jellyfin.org) servers. No subscription, no ads, no tracking.<br>
<sub>A player only: it comes with no films, and [we do not support piracy](#about-the-name-and-piracy).</sub>

[**⬇ Download**](https://github.com/orphanking1212/OrphanJelly/releases/latest) &nbsp;·&nbsp;
[**📖 Install guides, step by step**](docs/install/README.md) &nbsp;·&nbsp;
[**🐞 Report a problem**](https://github.com/orphanking1212/OrphanJelly/issues)

<img src="docs/images/multiverse.jpg" width="880" alt="The Multiverse: a library shown as a map of galaxies, one for each film series">

</div>

## What makes it different

### 🌌 The Multiverse
Your library becomes a star map. Marvel, Star Wars, Middle-earth and dozens more each get their own galaxy, and OrphanJelly sorts the films by itself. Fly in, watch a whole saga in **story order or release order**, and see how far you are.

### ⛏️ Movie night in Minecraft
Send a film from your phone or PC to a screen **inside your Minecraft world**, for everyone on the server. It starts where you left off. Needs the [Jellywater add-on](https://github.com/orphanking1212/waterframes/releases) for the WaterFrames mod.

### 🌙 Voice and night mode
Explosions too loud, whispers too quiet? **Voice boost** lifts the dialogue. **Night mode** makes speech, quiet scenes and explosions about equally loud. In our test scene the gap between whispers and explosions shrank from 28 to 5 decibels.

### ✨ Video polish
Old or heavily compressed files look cleaner: less noise, smoother skies, a touch of sharpening. It runs on your device, so your server has nothing extra to do.

### 📺 Your phone finds your TV
Send videos to **Roku, Chromecast, DLNA TVs** and other Jellyfin apps. Roku needs no Google account or cloud: phone and Roku talk directly.

### 🧸 A profile for the kids
**Who's watching?** Your profile shows everything; the Kids profile only what suits their age. Leaving it takes your PIN. It is built into the app on every device, TVs and Roku included. [How it works](docs/install/kids.md)

### 🔎 Search that forgives, and ideas for tonight
Type `coper mon` and find *Copper Moon*. Titles appear while you type, mistakes and half words included. The home screen suggests unwatched titles from **your own library** that resemble what you watched last. This happens between your device and your server; nobody else learns what you watch.

<table><tr>
<td><img src="docs/images/galaxy.jpg" alt="One galaxy up close"></td>
<td><img src="docs/images/home.jpg" alt="Home screen on a computer"></td>
<td><img src="docs/images/tv.jpg" alt="Movies on a TV"></td>
<td><img src="docs/images/who.jpg" alt="Choosing between your own profile and Kids"></td>
</tr></table>

## Where it runs

| | Device | Which look | Guide |
| --- | --- | --- | --- |
| 📱 | **Android**, **GrapheneOS** | Full app | [Install](docs/install/android.md) |
| 📱 | **iPhone, iPad** | Full app | [Install](docs/install/iphone.md) |
| 💻 | **Windows** | Full app | [Install](docs/install/windows.md) |
| 💻 | **Mac** | Full app | [Install](docs/install/mac.md) |
| 🐧 | **Linux, Steam Deck** | Full app | [Install](docs/install/linux.md) |
| 🍓 | **Raspberry Pi** | Full app | [Install](docs/install/raspberry-pi.md) |
| 📺 | **Google TV, Android TV, older Fire TV** | Full app | [Install](docs/install/android-tv.md) |
| 🎮 | **Xbox** | Full app | [In the browser (easy)](docs/install/browser.md) or [as its own app](docs/install/xbox.md) |
| 💻 | **Chromebook**, any computer's browser | Full app | [Install](docs/install/browser.md) |
| 📺 | **Roku** | TV app | [Install](docs/install/roku.md) |
| 📺 | **LG** | TV app | [Install](docs/install/lg.md) |
| 📺 | **Samsung** | TV app | [Install](docs/install/samsung.md) |
| 📺 | **New Fire TV** (Vega OS) | TV app | [Install](docs/install/fire-tv-vega.md) |
| 📺 | **Apple TV** | TV app | [Install](docs/install/apple-tv.md) |
| 📺 | **Other TVs with a web browser**, such as many Hisense, Philips and Panasonic models | TV app | [Install](docs/install/browser.md) |
| 🏭 | **Titan OS, VIDAA, Vizio** | TV app | Ready, but [waiting for the TV makers](docs/tv-makers.md) |

## What each version can do

| Feature | Phones, tablets, Google TV | Windows, Mac, Linux, Pi | Xbox and browsers | Roku and TV apps |
| --- | :-: | :-: | :-: | :-: |
| The Multiverse | ✅ star map | ✅ star map | ✅ star map | ✅ timeline |
| Send to Minecraft | ✅ | ✅ | ✅ | – |
| Voice boost and night mode | ✅ | ✅ | ✅ | – |
| Same volume for every movie and show | ✅ | ✅ | ✅ | – |
| Video polish | ✅ light | ✅ full | ✅ | – |
| Send videos to a TV | ✅ | ✅ | other Jellyfin apps | receives them |
| Downloads for offline | ✅ | ✅ | – | – |
| Picture in picture | ✅ Android phones and tablets | ✅ | where the browser can | – |
| Watch together (SyncPlay) | ✅ | ✅ | ✅ | ✅ |
| Kids profile with a PIN | ✅ | ✅ | ✅ | ✅ |
| Recommendations from your library | ✅ | ✅ | ✅ | ✅ |
| Search that forgives mistakes | ✅ | ✅ | ✅ | ✅ |
| Request movies (Seerr, optional) | ✅ | ✅ | ✅ with the helper | ✅ |
| Skip intros, recaps and credits | ✅ | ✅ | ✅ | ✅ |
| Favorites, mark as watched | ✅ | ✅ | ✅ | ✅ |
| Next episode by itself, buttons for the next and the previous one | ✅ | ✅ | ✅ | ✅ |
| Quality that follows your connection, or stays where you set it | ✅ | ✅ | ✅ | ✅ |
| Find subtitles online | ✅ | ✅ | ✅ | ✅ |
| 15 themes | ✅ | ✅ | ✅ | ✅ |
| Build your own home screen | ✅ | ✅ | ✅ | – |
| Game controller | ✅ | ✅ | ✅ | remote |
| Quick Connect, no typing | ✅ | ✅ | ✅ | ✅ |

## Compared with others

| | OrphanJelly | Official Jellyfin apps | Netflix, Disney+ and co. |
| --- | :-: | :-: | :-: |
| Plays your own files, no monthly fee | ✅ | ✅ | ❌ |
| Library as a universe map with story order | ✅ | ❌ | ❌ |
| Plays inside Minecraft | ✅ | ❌ | ❌ |
| Boosts dialogue, evens out loud scenes | ✅ | some apps | some services |
| Cleans up noisy video on your device | ✅ | ❌ | ❌ |
| Kids profile you can switch to without signing out | ✅ | ❌ (needs its own account) | ✅ |
| Requesting new titles built in | ✅ | ❌ | ❌ |
| Watch together | ✅ | most apps | some services |
| In your device's app store | ❌ | ✅ | ✅ |

OrphanJelly is a hobby project made with a lot of help from AI. If your device's official Jellyfin app does all you need, it is a fine choice too.

## How well tested is it?

The same walk through the app runs automatically on Android, Google TV, iPhone, iPad, Windows, Mac and Linux: setup, sign-in, three kinds of video, pausing, jumping, picture in picture, night mode, search, the kids' profile and Seerr. The TV apps were tested on LG's, Samsung's, Amazon's and Apple's virtual TVs, the Roku channel in an open source Roku simulator, and the browser version in Chrome posing as an Xbox. The Xbox app was tested on Windows, which runs the same kind of app, and the Titan OS, VIDAA and Vizio versions in Chrome posing as those TVs.

**Not tried on the real thing yet:** Xbox, Apple TV, Raspberry Pi, GrapheneOS, iPhone, LG, Samsung, Vega OS, Titan OS, VIDAA and Vizio TVs. If you have one, please [tell us](https://github.com/orphanking1212/OrphanJelly/issues) how it went.

## About the name, and piracy

"OrphanJelly", "Movie Orphanage" and the other playful names in this app are **purely creative expression and free speech**. They are not a hint, a code word or a message about where films should come from, and no harm or disrespect is meant to anyone.

**We do not endorse, recommend or support piracy.** OrphanJelly is only a player:

- It comes with no films, shows, links or sources, and it does not search the internet for any. Offline downloads come only from your own Jellyfin server.
- It only plays what is already on a Jellyfin server you have access to.
- Seerr is a separate, optional program. OrphanJelly only passes your request on to a Seerr server that you or a friend run.

Please only use media you have the right to use, such as your own discs and recordings, and follow the laws where you live. What is on a server is the responsibility of the people who run and use it.

## For developers

| Folder | What is inside |
| --- | --- |
| `lib/` | The full app (Flutter) for phones, computers and browsers |
| `roku-build/` | The Roku channel (BrightScript), [more](roku-build/README.md) |
| `tv/` | The same TV app for LG, Samsung, Vega OS, Apple TV and browsers (React Native), [more](tv/README.md) |
| `browser/` | Packs the browser version with its Docker helper |
| `packages/` | media_kit's packages, pointed at the full player builds |
| `integration_test/` | The walk through the app that runs on every system |

```bash
flutter pub get && flutter run      # start the full app
flutter analyze && flutter test     # check it
```

## Licence

[GPL-3.0](LICENSE). You may use, change and share it, as long as your version stays open too. The video player inside is [mpv](https://mpv.io) with [FFmpeg](https://ffmpeg.org), through [media_kit](https://github.com/media-kit/media-kit). The button icons are Google's [Material Icons](https://fonts.google.com/icons) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), saved as pictures for the TV apps. Film and brand names belong to their owners. OrphanJelly is not affiliated with Jellyfin or any streaming service.
