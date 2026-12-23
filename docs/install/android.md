# Android phones and tablets, GrapheneOS

**You need:** Android 7 or newer and the file ending in `Android-and-FireTV.apk`.

## Install

1. On the phone, open the [releases page](https://github.com/orphanking1212/OrphanJelly/releases/latest) and tap the Android file under Assets.
2. Open the finished download: tap the notification, or find it in **Files > Downloads**.
3. Android asks whether your browser may install apps. Tap **Settings**, turn on **Allow from this source**, and go back.
4. Tap **Install**, then **Open**.
5. Continue with [First start](first-start.md).

If Android says the developer is not verified: Google is bringing in this check country by country. OrphanJelly is not registered with Google. Android then sends you through extra steps to allow such apps, which can include a waiting time of one day.

## GrapheneOS and phones without Google

Use the same file and the same steps. The app contains nothing from Google and needs neither Google Play nor Play services.

- When installing, leave the **Network** permission on. Without it the app cannot reach your server.
- If the app closes by itself: Settings > Apps > OrphanJelly > **Exploit protection compatibility mode**, turn it on and try again.

Tested on a virtual phone without Google, not yet on a GrapheneOS phone.

## Update

The app tells you when there is a new version. Download it and install it over the old one. Your sign-in and settings stay.

## Remove

Hold the app icon > App info > Uninstall. This also deletes downloads made in the app.

## Problems

| What you see | Try this |
| --- | --- |
| App not installed | Free up space (the file is about 110 MB), or restart the phone. If you installed OrphanJelly from somewhere else before, uninstall that one first. |
| There was a problem parsing the package | The download is incomplete. Download it again. |
| No picture or stuttering | In the app: Settings > Playback > Hardware decoding, choose another option. |
| Your TV is missing in the cast list | Phone and TV must be on the same Wi-Fi, not a guest network. Turn off any VPN. |
