# Xbox: the real app

**The easy way:** the [browser version](browser.md) works in Microsoft Edge without any of the steps below. If you are new to this, start there.

This guide installs OrphanJelly as its own app: its own tile, the full screen, no address to type, and no helper needed for Seerr.

**You need:**

- an Xbox One, Series S or Series X
- a computer on the same network
- a Microsoft developer account. Microsoft now offers it free to individuals in many countries; elsewhere there is a small one-time fee.
- the file with `Xbox-app.zip` in its name, unpacked

**Good to know first:** this uses the console's Developer Mode. While it is on, your normal games do not start; you switch back when you want to play. If you do not want that, use the browser version.

## 1. Turn on Developer Mode

1. On your computer, sign up as an **individual** at [storedeveloper.microsoft.com](https://storedeveloper.microsoft.com).
2. On the Xbox, open the Store, search for **Xbox Dev Mode** and install it.
3. Open it and follow the steps until it shows a code.
4. On your computer, open [partner.microsoft.com/xboxconfig/devices](https://partner.microsoft.com/xboxconfig/devices), sign in and enter the code.
5. On the Xbox, choose **Switch and restart**.

## 2. Install OrphanJelly

1. The Xbox now starts in **Dev Home**. Under **Remote Access**, open the settings, turn on the **Xbox Device Portal** and set a user name and password.
2. Dev Home shows an address such as `https://192.168.1.20:11443`. Open it in your computer's browser. The browser warns about the certificate: that is normal for this page, continue.
3. On the page's **Home**, choose **Add**. Pick the `OrphanJelly-Xbox` file, choose **Next**, add every file from the **Dependencies** folder, and choose **Start**.
4. Back on the Xbox, find OrphanJelly in Dev Home. Press the **View button** (two squares) on it, open **View details**, and change the type from **Game** to **App**.
5. Open it. Continue with [First start](first-start.md).

## Using it

Stick or D-pad moves, **A** selects, **B** goes back, **LB / RB** change tabs. In a video, **A** pauses, left and right jump.

**Minecraft and WaterFrames:** the Send to WaterFrames button is there too. It plays your film on a frame in a Minecraft game on a PC with the [Jellywater add-on](https://github.com/orphanking1212/waterframes/releases). Minecraft on Xbox is a different game and cannot load WaterFrames itself.

## Update, remove, and back to games

- **Update:** install the newer file the same way.
- **Remove:** in Dev Home, press the View button on OrphanJelly and choose **Uninstall**.
- **Back to games:** in Dev Home, choose **Leave Dev Mode**.

## Problems

| What you see | Try this |
| --- | --- |
| "Dependency" error while installing | Add every file from the Dependencies folder too. |
| It does not reach Jellyfin | Use the server's address, not `localhost`. Does the address open on your phone? |
| It closes or shows a message at the start | In the Device Portal open **File explorer > LocalAppData > OrphanJelly > LocalState** and send us `orphanjelly.log` in [an issue](https://github.com/orphanking1212/OrphanJelly/issues). |

Built and tested on Windows, which runs the same kind of app. **Not yet tried on a real Xbox.**
