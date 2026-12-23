# Seerr: requesting movies and shows (optional)

[Seerr](https://docs.seerr.dev) (also Jellyseerr or Overseerr) lets people ask for movies and shows. If you connect it, OrphanJelly gets a **Movie Orphanage** tab on the home screen.

**You do not use Seerr?** Skip it during setup. The tab is not shown, and nothing else changes.

## Connect it

- **During setup:** fill in the Seerr step instead of skipping it.
- **Later, on phones and computers:** Settings > **Requests & Seerr**.
- **Later, on TVs:** Settings > **Connect Seerr (optional)**.

1. Type Seerr's address. Any address works:

   | Where Seerr runs | What to type |
   | --- | --- |
   | Docker, or a computer at home | that computer's address and Seerr's port: `192.168.1.10:5055` |
   | Your own domain | `seerr.example.com` |
   | A folder on your domain | `example.com/seerr` |

   OrphanJelly tries `https`, `http` and port 5055 for you. If you type `https://` yourself, it only uses that.
2. Sign in with your Jellyfin account or a Seerr account, or use an API key (in Seerr: Settings > General).
3. The home screen adds Movie Orphanage right away.

To remove it, choose **Disconnect** (on TVs **Disconnect Seerr**) in the same place.

## Docker

Names like `http://seerr:5055` or `http://172.17.0.3:5055` only work between containers. Phones and TVs need the address of the **computer that runs Docker**, and Seerr's port must be published: `ports: - "5055:5055"` in its compose file.

## Special cases

- **LG and Samsung apps:** use the API key. These TVs do not keep a password sign-in.
- **Xbox and other browsers:** browsers may not talk to Seerr directly. The [helper](browser.md) connects them.

## It does not connect

1. Open Seerr's address in a browser on your phone. It has to open there first.
2. "Rejected the API key or sign-in": sign in to Seerr itself once with the same account. New Jellyfin users may have to be imported in Seerr first (Users > Import).
3. A phone works at home but not outside: `192.168...` addresses only work at home.
