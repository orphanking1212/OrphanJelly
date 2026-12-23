# Mac

**You need:** macOS 12 or newer and the file ending in `Mac-unsigned.zip`.

## Install

1. Download the file from the [releases page](https://github.com/orphanking1212/OrphanJelly/releases/latest) and double-click it to unpack.
2. Drag **OrphanJelly** into your **Applications** folder.
3. Double-click it. macOS says it cannot check the app, because it is not registered with Apple. Click **Done**.
4. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to OrphanJelly. Confirm with your password. You only do this once per version.
5. If macOS asks to find devices on your local network, click **Allow**. Casting needs it.
6. Continue with [First start](first-start.md).

## Update and remove

Drag the new version into Applications and choose **Replace**; then do step 4 again. To remove it, drag it to the Trash.

## Problems

| What you see | Try this |
| --- | --- |
| "OrphanJelly is damaged" | Open Terminal and run `xattr -cr /Applications/OrphanJelly.app`, then open it again. |
| Your TV is missing in the cast list | System Settings > Privacy & Security > Local Network > turn on OrphanJelly. |
