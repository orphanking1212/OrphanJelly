# New Fire TVs with Vega OS

**First check:** Settings > My Fire TV > About. If it says **Fire OS**, use the much easier [Android guide](android-tv.md). This page is only for **Vega OS**.

**You need:** a Mac or Linux computer (Amazon's tools do not run directly on Windows; Ubuntu in WSL is a way around that), a free Amazon developer account, and the file ending in `FireTV-VegaOS.vpkg`.

## Install

1. Create a free account at [developer.amazon.com](https://developer.amazon.com).
2. Install Amazon's Vega SDK as described in [Amazon's guide](https://developer.amazon.com/docs/vega/2.0/setup-overview). Check it with `vega --version`.
3. On the Fire TV: Settings > My Fire TV > About > **Developer Mode** and confirm. It shows a 6-digit code.
4. On the computer, sign in and enter that code. The Fire TV restarts.

   ```bash
   vega devmode login
   vega devmode enable-device --code 123456
   ```
5. Connect the Fire TV to the computer as [Amazon describes](https://developer.amazon.com/docs/vega/2.0/developer-mode) and check that it is listed:

   ```bash
   vega device list
   ```
6. Install the app. Use the exact name of your downloaded file.

   ```bash
   vega device install-app --packagePath OrphanJelly-v1.0.3-FireTV-VegaOS.vpkg
   ```
7. Open OrphanJelly on the Fire TV and continue with [First start](first-start.md).

Amazon changes these tools now and then. If a command is refused, its guide linked above has the current one.

## Update and remove

Install a newer file the same way. To remove it: Settings > Applications > Manage Installed Applications > OrphanJelly.

## Problems

| What you see | Try this |
| --- | --- |
| `vega device list` is empty | Restart the Fire TV, check cable or network, and make sure Developer Mode is still on. |
| Some videos take longer to start | This Fire TV plays H.264 MP4 files directly. Your server converts everything else. |
