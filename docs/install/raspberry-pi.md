# Raspberry Pi and other ARM computers

**You need:** a Raspberry Pi 4, 5 or 400 (or another 64-bit ARM computer) with a desktop, and the file ending in `RaspberryPi-ARM64.tar.gz`.

**Check that your system is 64-bit:** open a terminal and run `uname -m`. It must say `aarch64`. If not, install *Raspberry Pi OS (64-bit) with desktop*, version Bookworm or newer.

## Install

1. In a terminal:

   ```bash
   sudo apt update
   sudo apt install libmpv2 libgtk-3-0 libsecret-1-0
   ```
2. Download the file from the [releases page](https://github.com/orphanking1212/OrphanJelly/releases/latest), then:

   ```bash
   mkdir -p ~/Apps/OrphanJelly
   tar -xzf ~/Downloads/OrphanJelly-*-RaspberryPi-ARM64.tar.gz -C ~/Apps/OrphanJelly
   ~/Apps/OrphanJelly/add-shortcut.sh
   ```
3. Open **OrphanJelly** from the menu and continue with [First start](first-start.md).

## Smooth video

- In the app: Settings > Playback > set **Video denoise & polish** to Off.
- If it still stutters, choose a lower quality there. Your server then does the hard work.

## Update and remove

Unpack a newer file into the same folder to update. To remove, run `~/Apps/OrphanJelly/add-shortcut.sh --remove` and delete the folder.

## Problems

| What you see | Try this |
| --- | --- |
| `cannot execute binary file` | Your system is 32-bit. See the check at the top. |
| `libmpv.so.2: cannot open shared object file` | Do step 1 again. |
| It forgets your sign-in | `sudo apt install gnome-keyring`, restart, sign in again. |

This version was opened and tested on an ARM computer at GitHub, not yet on a real Raspberry Pi.
