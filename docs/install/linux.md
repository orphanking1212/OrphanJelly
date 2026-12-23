# Linux PCs and Steam Deck

**You need:** a 64-bit PC with Debian 12, Ubuntu 24.04, Linux Mint 22, Fedora, Arch or anything as new, and the file ending in `Linux-x64.tar.gz`.

Raspberry Pi or another ARM computer? Use [this guide](raspberry-pi.md).

## Install

1. Install the video library the app uses. Open a terminal and run the line for your system:

   | System | Command |
   | --- | --- |
   | Debian, Ubuntu, Mint, Pop!_OS | `sudo apt install libmpv2 libsecret-1-0` |
   | Fedora | `sudo dnf install mpv-libs libsecret` |
   | Arch, Manjaro, EndeavourOS | `sudo pacman -S mpv libsecret` |
   | openSUSE | `sudo zypper install libmpv2 libsecret-1-0` |

2. Download the file from the [releases page](https://github.com/orphanking1212/OrphanJelly/releases/latest), then unpack it where it can stay:

   ```bash
   mkdir -p ~/Apps/OrphanJelly
   tar -xzf ~/Downloads/OrphanJelly-*-Linux-x64.tar.gz -C ~/Apps/OrphanJelly
   ```
3. Add it to your app menu and desktop:

   ```bash
   ~/Apps/OrphanJelly/add-shortcut.sh
   ```
4. Open **OrphanJelly** from your app menu.
5. Continue with [First start](first-start.md).

**Steam Deck:** switch to desktop mode first. If the app does not open because `libmpv` is missing, use the [browser version](browser.md): SteamOS removes extra packages at every update.

## Update

Unpack the new file into the same folder. Your settings stay.

## Remove

Run `~/Apps/OrphanJelly/add-shortcut.sh --remove`, then delete the folder.

## Problems

Start it in a terminal to see what is wrong: `~/Apps/OrphanJelly/orphanjelly`

| What you see | Try this |
| --- | --- |
| `libmpv.so.2: cannot open shared object file` | Do step 1 again. |
| `GLIBC_2.xx not found` | Your system is too old for this version. Update it, or use the browser version. |
| It forgets your sign-in | Your desktop has no password storage. Install `gnome-keyring` or KDE Wallet and sign in again. |
| Your TV is missing in the cast list | Your firewall blocks the search. Allow your home network in its settings. |
