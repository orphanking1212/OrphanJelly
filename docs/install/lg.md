# LG TVs

**The easy way:** the [browser version](browser.md) opens in the TV's web browser and needs none of the steps below.

This guide installs the real app. **You need:** an LG TV from 2020 or newer (webOS 5), a computer on the same network, a free LG account, and the file ending in `LG.ipk`.

**Good to know first:** LG's developer mode ends after about 1000 hours, and LG then removes apps added this way. Open the Developer Mode app now and then and press **Extend**.

## 1. Prepare the TV

1. Create a free account at [webostv.developer.lge.com](https://webostv.developer.lge.com).
2. On the TV, open the LG Content Store and install **Developer Mode**.
3. Open it, sign in, and turn on **Dev Mode Status**. The TV restarts.
4. Open Developer Mode again and turn on **Key Server**. Leave it open: you need the **IP address** and the **passphrase** it shows.

## 2. Install from your computer

**With a window (easiest):** install [webOS Dev Manager](https://github.com/webosbrew/dev-manager-desktop/releases), a free community program. Click **Add device**, choose Developer Mode, and enter the TV's IP address and passphrase. Then open **Apps > Install** and choose the `LG.ipk` file.

**With LG's own tools:** install [Node.js](https://nodejs.org), open a terminal and run:

```bash
npm install -g @webos-tools/cli
ares-setup-device          # add: name "tv", the TV's IP address, port 9922, user "prisoner"
ares-novacom --device tv --getkey     # asks for the passphrase
ares-install --device tv OrphanJelly-v1.0.3-LG.ipk
```

Use the exact name of your downloaded file in the last line.

OrphanJelly now appears among your apps. Continue with [First start](first-start.md).

## Update and remove

Install the newer file the same way. To remove it, hold OK on the app and choose delete.

## Problems

| What you see | Try this |
| --- | --- |
| The computer cannot connect | Is Key Server on? Did the TV's IP address change? Same network? |
| The app has disappeared | Developer mode ran out. Turn it on again and reinstall. |
| Seerr password is not accepted | Use Seerr's API key on LG. See [Seerr](seerr.md). |
