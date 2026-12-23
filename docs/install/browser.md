# Xbox, TV browsers and everything else

The browser version needs **nothing installed on the TV or Xbox**. You put it on your server once, and every device in your home can open it.

- **Xbox, computers, phones and Chromebooks** get the full app, the same as on a Linux PC.
- **TVs with a remote** get the TV app, the same as on a Roku.

It chooses by itself.

**You need:** the zip with `Browser` in its name, unpacked on the computer that runs Jellyfin.

## Which way?

| | Way A: Docker helper | Way B: Jellyfin's web folder |
| --- | --- | --- |
| You use Docker | Best | |
| You want Seerr on Xbox or TV browsers | Needed | Not possible |
| Jellyfin is installed directly on Windows or Linux | Possible | Easiest |
| Survives Jellyfin updates | Yes | Copy it again after an update |

## Way A: Docker helper

1. Put the unpacked folder where it can stay, for example `~/orphanjelly-browser`.
2. Open **docker-compose.yml** in a text editor and change the addresses:

   ```yaml
   JELLYFIN_URL: "http://192.168.1.10:8096"   # your Jellyfin
   SEERR_URL: ""                              # your Seerr, or leave it empty
   ```
   Use your computer's address, never `localhost`. For Seerr any address works, for example `http://192.168.1.10:5055` or `https://seerr.example.com`. No Seerr? Leave it empty.
3. Open a terminal **in that folder** and run:

   ```bash
   docker compose up -d
   ```
   With Podman: `podman-compose up -d`.
4. On the TV or Xbox, open `http://192.168.1.10:8097` (your computer's address, then **:8097**).

After changing an address, run `docker compose up -d --force-recreate`. To see what is wrong, run `docker logs orphanjelly`.

## Way B: Jellyfin's web folder

1. Copy the folder **orphanjelly** (the inner one, with `index.html` in it) into Jellyfin's web folder:

   | Jellyfin on | Web folder |
   | --- | --- |
   | Windows | `C:\Program Files\Jellyfin\Server\jellyfin-web\` |
   | Debian, Ubuntu | `/usr/share/jellyfin/web/` |
   | Fedora | `/usr/share/jellyfin-web/` |

   On Linux: `sudo cp -r orphanjelly /usr/share/jellyfin/web/`
2. On the TV or Xbox, open `http://192.168.1.10:8096/web/orphanjelly/index.html` with your server's address.

## On an Xbox

1. Open **Microsoft Edge** and go to the address.
2. If the stick moves a mouse pointer, hold the **Menu button** (three lines) for a few seconds. Edge switches between pointer and game controls.
3. With game controls: stick or D-pad moves, **A** selects, **B** goes back, **LB / RB** change tabs. In a video, **A** pauses, left and right jump.
4. Add the page to your favourites, or pin it to Home from Edge's menu.

**Minecraft and WaterFrames:** the full app has the Send to WaterFrames button on the Xbox too: choose a film on the Xbox and it plays on a frame in a Minecraft game on a PC with the [Jellywater add-on](https://github.com/orphanking1212/waterframes/releases). WaterFrames itself is a mod for Minecraft Java. Minecraft on Xbox is a different game and cannot load it.

## On a TV

1. Open the TV's **web browser** app and type the address.
2. Save it as a favourite or bookmark, so you only type it once.
3. Arrows move, OK selects, Back goes back. If your TV shows a mouse pointer instead, buttons appear in the corner.

To choose the version yourself, add `/tv/index.html` or `/app/index.html` to the address.

## Update

Unpack the new zip over the old folder. With Docker, keep your `docker-compose.yml` and run `docker compose up -d --force-recreate`. Then reload the page.

## What a browser cannot do

Save downloads, or search your home for a Roku or Chromecast (other open Jellyfin apps still show up). Voice boost, night mode and video polish do work, on the Xbox too; if a browser is too weak for the polish, the normal picture stays. Your server converts videos the browser cannot play.

## Problems

| What you see | Try this |
| --- | --- |
| The page does not open | Check it on your phone first. The server's firewall must allow port 8097 (Way A) or 8096 (Way B). |
| It opens, but does not reach Jellyfin | Your Jellyfin address is wrong or says `localhost`. If the page starts with `https`, Jellyfin's address must too. |
| Seerr: "This page may not talk to that address" | Use Way A and fill in `SEERR_URL`. |
| The old version is still shown | Reload the page. On a TV, clear the browser's history. |
| The TV shows a blank page | Its browser is too old. Try the TV app directly: add `/tv/index.html`. |

Tested in Chrome on a PC, also posing as an Xbox and as a Hisense TV. Not yet tested on the real devices.
