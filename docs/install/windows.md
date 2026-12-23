# Windows

**You need:** Windows 10 or 11 (64-bit) and the file ending in `Windows.zip`.

## Install

1. Download the file from the [releases page](https://github.com/orphanking1212/OrphanJelly/releases/latest).
2. Right-click it > **Extract All**. Choose a place where it can stay, such as `C:\Users\YOU\OrphanJelly`. Do not run it from inside the zip.
3. Open the new folder and double-click **orphanjelly.exe**.
4. If Windows shows **Windows protected your PC**, click **More info > Run anyway**. It appears because the app has no paid certificate.
5. If the firewall asks, allow **private networks**. Casting to a TV needs this.
6. For a desktop icon and a start menu entry, double-click **Add shortcuts.cmd**.
7. Continue with [First start](first-start.md).

## Update

The app tells you about new versions. Close it, extract the new zip, and replace the old folder's files. Your settings are stored elsewhere and stay.

## Remove

Open Command Prompt in the folder, run `"Add shortcuts.cmd" /remove`, then delete the folder. Settings are in `%APPDATA%\io.github.orphanking1212`; delete that too if you want no traces.

## Problems

| What you see | Try this |
| --- | --- |
| A `.dll` is missing | Extract the whole zip, and keep all files together. If it names `VCRUNTIME` or `MSVCP`, install Microsoft's [Visual C++ Redistributable (x64)](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist). |
| Your TV is missing in the cast list | Windows Settings > Network > your network > set it to **Private**. |
| No picture | In the app: Settings > Playback > Hardware decoding > Off. |
