# OrphanJelly for Roku

A standalone Jellyfin client channel for Roku written in BrightScript, plus a
local-network direct-connection mode so the OrphanJelly phone/desktop app can
play to a Roku and control playback without relying on Google Cast or the
Jellyfin cloud.

## Features

- Three-step setup: connect a Jellyfin server, sign in with username/password
  or Quick Connect, then optionally connect Overseerr/Jellyseerr/Seerr.
- Automatic server discovery of libraries and session persistence between
  launches (Roku registry section `OrphanJelly`), including the server URL and
  last username.
- Home rows: Continue Watching, Next Up, Recently Added, Recommended for You.
  Titles in the other rows change places at every start.
- Sidebar navigation: Home, Favorites, one entry per library (Movies, TV
  Shows, Box Sets, mixed libraries), Search and Settings.
- Search across movies, series, episodes and box sets.
- Details screen with one row of small buttons, episodes as tiles, the full
  description of the chosen episode, Box Set children, play/resume, next-up for series, favorite toggle and
  watched/unwatched toggle.
- HLS playback through Jellyfin's transcoder (H.264/AAC), resume from the saved
  position, skips of 10 s that add up to 5 minutes, a time bar to move along, audio, subtitle, version and quality choice
  before and during playback, an Info panel, progress
  reporting (`/Sessions/Playing`, `/Sessions/Playing/Progress`,
  `/Sessions/Playing/Stopped`) and automatic next episode for series.
- Home tabs for Movie Orphanage (Seerr), SyncPlay and Multiverse, genre rows,
  and fifteen themes that match the main app. Matrix Rain has five color levels.
- Finds and downloads subtitles from the internet before or during playback,
  through the server's subtitle plugin (for example Open Subtitles).
- Plays the original file when the Roku supports it (H.264, and HEVC where the
  Roku says it can), otherwise a repacked or converted stream.
- Automatic quality goes down a step when the video keeps running dry and up
  again after a calm while. A chosen quality is always converted to that size.
- The place is saved exactly, also in the first minutes, and handed over later
  if the server could not be reached.
- Automatic recovery: a stream that fails or stalls for 45 seconds restarts
  from the same place in another way, up to four times. A connection that breaks
  off is not taken for the end of an episode.
- Receiver mode: playback started from the OrphanJelly app with on-screen
  controls and remote-control bridge support.

## Requirements

- A Jellyfin server reachable from the Roku over the local network.
- The Roku on the same LAN as the server and the OrphanJelly controller app.
- Roku **Developer mode** enabled to sideload the channel.

## Sideloading

1. On the Roku, enable Developer mode (Home → Settings → System → Advanced
   system settings → Developer options → Enable developer mode) and note the
   Roku's IP address and the developer password you set.
2. Build a zip whose root contains `manifest`:

   ```bash
   cd roku-build
   zip -r ../roku-build.zip . -x 'README.md'
   ```

3. Open the Roku developer page in a browser at `http://<roku-ip>` and sign in
   as `rokudev` with your developer password. Upload `roku-build.zip` under
   **Packager → Upload** (or use the Roku VSCode extension).
4. Launch **OrphanJelly** from the Roku home screen.

The channel appears as the developer app `dev` to ECP. After any change to
`roku-build/`, re-zip and re-upload, or use the Roku VSCode extension's run
command.

## First run (3 steps)

1. **Server connect** – enter the Jellyfin server URL (for example
   `http://192.168.1.10:8096`) and choose **Connect**. The channel tests
   `/System/Info/Public` and saves the URL and server name.
2. **Jellyfin login** – enter your username and password and choose **Sign In**,
   or choose **Quick Connect** and enter the displayed code at
   `http://<server>/quickconnect` from a signed-in browser/device. The session
   is saved immediately; use **Change Server** or Back to return to step 1.
3. **Seerr login (optional)** – enter an Overseerr/Jellyseerr/Seerr URL and
   choose a method: **Jellyfin account**, **Local Seerr account**, or **API
   key**. Choose **Connect Seerr** to verify and save it, or **Skip for now**.
   Seerr credentials are stored as a session cookie (or API key) on the Roku;
   passwords are only kept in memory during sign-in.

Later launches go straight to Home while the Jellyfin session is valid. Use
**Settings → Sign Out** to clear the Jellyfin session and **Disconnect Seerr**
to remove the saved Seerr connection.

## Remote controls during playback

| Key | Action |
| --- | --- |
| OK | Skip intro/outro/recap when the button is showing, otherwise pause / resume |
| Left / Right | Skip 10 s; presses add up, to 5 minutes at most |
| Up, then Left / Right | Move along the time bar as far as you like; OK plays from there, Back cancels |
| Up / Down | Show controls, then move between Skip, the progress bar and the buttons |
| Play | Pause / resume |
| `*` | Show or hide controls |
| Back | Close the track list or controls, then stop playback |

The buttons on the left are Previous episode, Start over, Back 10 seconds,
Play/Pause, Forward 10 seconds and Next episode; on the right Audio, Subtitles,
Quality (and version) and Info. The Subtitles list ends with
**Find more online...**, which needs a subtitle plugin on the server and an
account that may manage subtitles. Skip buttons fade after 8
seconds and return while the controls are open.

On a details page, Quality, Audio and Subtitles can be chosen before pressing
Play. For an episode in a series list, press `*` to open its own page first.

Track switching and Info also work for playback started by the OrphanJelly app
(receiver mode). Next episode is only available for playback started on the TV.

## Direct connection from OrphanJelly (no casting)

The Flutter app's Cast button lists Rokus discovered with SSDP
(`roku:ecp`). When you pick a Roku, `RokuReceiver` does two things:

1. **Launches the channel** over ECP:

   ```http
   POST http://<roku-ip>:8060/launch/dev
     ?url=<encoded Jellyfin HLS URL>
     &title=<encoded title>
     &start=<start seconds>
     &ojUser=<Jellyfin user id>
     &ojControl=http://<controller-lan-ip>:<ephemeral-port>
   ```

   The channel's `Main` receives these as launch arguments (or as an input event
   if the channel is already running) and starts playback in receiver mode. The
   server URL, API key, item/media-source/play-session ids are recovered from
   the stream URL so the Roku can report progress to Jellyfin.

   Before launching, the app wakes a TV in standby and checks that the
   OrphanJelly channel is installed. A failed launch is tried once more.

2. **Starts a local HTTP bridge** in the Flutter app (`dart:io` `HttpServer`,
   bound to `0.0.0.0` on an ephemeral port). The channel polls it and posts its
   state back:

   - `GET /poll?since=<seq>` returns
     `{"commands":[{"seq":123,"cmd":"pause|resume|seek|stop","at":<seconds>}]}`.
     Commands are drained by sequence number; the queue is capped at 100 entries.
   - `POST /status` receives JSON such as
     `{"position":123.4,"duration":3600,"paused":false,"state":"play|pause|buffer|finished|stopped|error","title":"...","error":"..."}`
     roughly every 0.7 s and on player state changes.

   The Flutter app passes its LAN IP (preferring an interface on the same /24 as
   the Roku) through `ojControl`. When a status message arrived in the last
   15 seconds, pause/resume/seek/stop are sent through the bridge. Otherwise the
   app falls back to ECP `POST /input?cmd=...` (delivered to the channel as an
   `roInputEvent`) and reads position/paused from
   `GET /query/media-player`.

   Closing the cast sheet keeps the connection. A bar in the app shows what is
   playing and opens the controls again. If the Roku stops answering or gives
   up on a video, the controls offer to resume from the last known position.

### Protocol notes

- All positions on the bridge are in seconds (floats); Jellyfin API positions
  are ticks (100-ns units) and are converted inside the channel.
- The channel reports `state:"play"` only once the Roku `Video` node is actually
  playing, so the Flutter app's "started" wait does not resolve during loading.
- Receiver-mode playback progress is reported to Jellyfin using the token and
  item identifiers embedded in the HLS URL.
- No cloud service or port forwarding is used; both directions are plain HTTP
  on the local network only.

## Troubleshooting

- **App cannot see the Roku:** make sure the Roku and phone/PC are on the same
  subnet and that client isolation/AP isolation is off on the Wi-Fi router.
  SSDP uses UDP 1900; ECP uses TCP 8060.
- **Direct controls do nothing but playback starts:** the phone/PC firewall may
  be blocking the ephemeral bridge port. Allow inbound connections for the
  OrphanJelly app on private networks (or rely on the ECP input fallback, which
  supports pause, resume, seek and stop but has slower status polling).
- **Playback fails:** check that the Jellyfin server can transcode to H.264/AAC
  and that the Roku can reach the server URL used in the stream.
- **Quick Connect code not appearing:** Quick Connect must be enabled in the
  Jellyfin server dashboard; otherwise use username/password sign-in.

## Layout

- `manifest` – channel manifest (`supports_input_launch=1`).
- `source/main.brs` – BrightScript entry point and input-event loop.
- `source/oj_util.brs` – JSON/field/string/URL/time helpers.
- `source/oj_api.brs` – Jellyfin and Seerr API helpers, session/Seerr storage,
  HTTP wrapper and stream URL/report payload builders.
- `images/` – shading behind the player controls.
- `components/Main.*` – scene/view router.
- `components/LoginView.*`, `HomeView.*`, `SearchView.*`, `DetailsView.*`,
  `SettingsView.*` – UI views.
- `components/PlayerView.*` – playback, overlays, track switching, progress
  reporting and remote-command handling.
- `components/ControlPoller.*` – background task that talks to the Flutter
  direct-control bridge.
- `components/ApiTask.*` – background HTTP request task.
- `components/OjPosterItem.*` – custom poster item for RowList/MarkupGrid.
