# Apple TV

Apple only allows apps that are signed. The download is **not** signed, so you sign it yourself with your own Apple account. This is one of the harder ones.

**You need:** an Apple TV HD or 4K, a Windows PC or Mac on the same network, and the file ending in `AppleTV-UNSIGNED.ipa`.

**Good to know first:** with a free Apple account the app stops opening after **7 days** and has to be installed again. A paid Apple developer account makes that one year.

## Install

1. On the computer, install [Sideloadly](https://sideloadly.io). It is not made by us or by Apple; many people use a separate Apple account for this.
2. On the Apple TV: Settings > **Remotes and Devices > Remote App and Devices**. Leave this screen open.
3. In Sideloadly, choose the Apple TV as the device and enter the code shown on the TV. On a Mac you can also pair it in Xcode: Window > Devices and Simulators.
4. Drag the `.ipa` file into Sideloadly, enter your Apple account, and click **Start**.
5. If the app does not open: Apple TV Settings > Privacy & Security > **Developer Mode** > on. The Apple TV restarts.
6. Open OrphanJelly and continue with [First start](first-start.md).

**With a Mac and Xcode** you can also build it yourself: run `tv/appletv/build.sh device` from the source code, then sign and install it from Xcode.

## Use

Swipe or press the edges to move, press to select, Menu or Back to go back, Play/Pause to pause.

## Problems

| What you see | Try this |
| --- | --- |
| The Apple TV is not in the list | Both must be on the same network. Close and reopen the screen from step 2. |
| It closes at once after a week | The 7 days are over. Install it again. |
| Maximum number of apps reached | A free account allows three such apps. Remove one. |

This version was tested in Apple's Apple TV simulator, not yet on a real one.
