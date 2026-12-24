# Roku

Roku's store does not carry OrphanJelly, so you add it through Roku's **developer mode**. It is free and made for this.

**You need:** a Roku on the same Wi-Fi as your computer, and the file ending in `Roku.zip`. **Do not unpack it.**

## 1. Turn on developer mode

1. On the Roku remote press: **Home** three times, **Up** twice, then **Right, Left, Right, Left, Right**.
2. A page opens. Write down the address it shows, like `http://192.168.1.50`.
3. Choose **Enable installer and restart** and accept the agreement.
4. Choose a password and write it down. The Roku restarts.

## 2. Install

1. Open the address you wrote down in a browser on your computer.
2. User name: `rokudev`. Password: the one you chose.
3. Click **Upload**, choose the `Roku.zip` file, then click **Install** (or **Replace**).
4. OrphanJelly opens on the Roku. Later you find it at the end of your home screen.
5. Continue with [First start](first-start.md).

## 3. Allow casting from your phone

On the Roku: Settings > System > Advanced system settings > **Control by mobile apps > Network access** > **Default** or **Permissive**.

## Update and remove

The Roku does not tell you about updates. **Update it whenever you update the app on your phone**, or the cast buttons may not work. Upload the new zip in the same place; your sign-in stays. To remove it, open the same page and click **Delete**.

A Roku holds only **one** app added this way. A new one replaces the old one.

## Problems

| What you see | Try this |
| --- | --- |
| The button combination does nothing | Press it a little faster, starting on the home screen. |
| The browser cannot open the address | Computer and Roku must be on the same network. Check the address under Settings > Network > About. |
| Forgot the password | Do the button combination again and choose a new one. |
| Pause, rewind or forward on the phone do nothing | The Roku has an older OrphanJelly. Upload the newest `Roku.zip`. |
| Install failed | You unpacked the zip, or your browser did. Use the original `.zip` file. In Safari: Settings > General > turn off "Open safe files after downloading". |
