# First start

## Phones, computers, Xbox and Android TV

1. **Welcome, look and system check.** Press Continue. You can change all of this later.
2. **Movie requests (optional).** Do you use Seerr? Connect it here. If not, choose **Skip for now**. See [Seerr](seerr.md).
3. Choose **Finish setup**.
4. Choose **Add your server**. Give it any name.
   - **Local URL:** your server's address at home, like `http://192.168.1.10:8096`.
   - **Remote URL:** the address you use away from home. Leave it empty if you have none.
5. Choose your server, then **Connect**, then **Continue to login**.
6. Sign in with your Jellyfin name and password, or use **Quick Connect**.

In the browser version the server is often filled in already.

## Roku, LG, Samsung, Fire TV (Vega OS), Apple TV and TV browsers

1. Select **Server URL**, press OK and type your server's address. Then choose **Connect**.
2. Sign in with your name and password. Typing on a remote is slow, so try **Quick Connect**: the TV shows a code, and you enter it in Jellyfin on your phone or computer under your profile > Quick Connect.
3. **Seerr (optional):** connect it, or choose **Skip for now**.

## It does not connect

| What you see | Try this |
| --- | --- |
| Could not reach the server | Open the same address in a browser on your phone. If that fails too, check that the server is on and both devices use the same Wi-Fi. |
| It works on the server but nowhere else | You typed `localhost`, or the server's firewall blocks port 8096. |
| Not authorized | Check capital letters in your name and password by signing in to Jellyfin in a browser. |
| Quick Connect is not available | The server's owner can turn it on in Jellyfin: Dashboard > General. |
| The video does not start | Jellyfin: Dashboard > Playback > Transcoding. The server must be able to convert videos for some devices. |
