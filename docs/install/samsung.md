# Samsung TVs

**The easy way:** the [browser version](browser.md) opens in the TV's web browser and needs none of the steps below. We recommend it unless you like tinkering.

Samsung TVs only accept apps signed with **your own** Samsung certificate, made for **your** TV. That is why the download is unsigned.

**You need:** a Samsung TV from 2020 or newer (Tizen 5.5), a computer on the same network, a free Samsung account, about an hour, and the file ending in `Samsung-UNSIGNED.wgt`.

## 1. Prepare the TV

1. Find your computer's IP address ([how](README.md#before-you-start)).
2. On the TV, open **Apps** and press **1 2 3 4 5** on the remote. No number keys? Use the number button to show them on screen, or the SmartThings app.
3. Turn **Developer mode** on and enter your **computer's** IP address.
4. Hold the TV's power button until it restarts. Apps now shows "Develop mode" at the top.

## 2. Prepare the computer

1. Install [Tizen Studio](https://developer.samsung.com/smarttv/develop/getting-started/setting-up-sdk/installing-tv-sdk.html). In its **Package Manager > Extension SDK**, install **Samsung Certificate Extension** and **TV Extensions**.
2. Open **Tools > Device Manager > Remote Device Manager**, press **+**, enter the TV's IP address (port 26101) and switch the connection on. Accept the question on the TV if one appears.

## 3. Make your certificate

1. Open **Tools > Certificate Manager** and press **+**.
2. Choose **Samsung**, not Tizen. Choose **TV**.
3. Create a new author certificate, choose a password, and sign in with your Samsung account.
4. Create a new distributor certificate. Your TV's ID (DUID) should already be listed, because the TV is connected.
5. Name the profile `orphanjelly`.

Keep this certificate and its password. Updates need the same one.

## 4. Sign and install

Open a terminal in your download folder. The `tizen` command is in Tizen Studio's `tools/ide/bin` folder.

```bash
tizen package -t wgt -s orphanjelly -- OrphanJelly-v1.0.2-Samsung-UNSIGNED.wgt
tizen install -n OrphanJelly-v1.0.2-Samsung-UNSIGNED.wgt
```

Use the exact name of your downloaded file. The first command signs it, the second sends it to the TV. OrphanJelly appears in Apps; continue with [First start](first-start.md).

## Update and remove

Sign and install the newer file with the same certificate. To remove it: Apps > settings > OrphanJelly > Delete.

## Problems

| What you see | Try this |
| --- | --- |
| The TV does not connect | The IP address in developer mode must be the computer's, not the TV's. Restart the TV as in step 1.4. |
| `Invalid certificate` or `Check certificate error` | You made a Tizen certificate instead of a Samsung one, or your TV's ID is missing in it. Do part 3 again. |
| `Author certificate not match` | An older copy was signed with another certificate. Remove it from the TV first. |
| Seerr password is not accepted | Use Seerr's API key on Samsung. See [Seerr](seerr.md). |
