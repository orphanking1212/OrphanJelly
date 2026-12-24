# Kids mode: a profile for children

OrphanJelly has two profiles: **yours**, with everything, and **Kids**, with only the titles that suit your child's age. It works the same on phones, computers, browsers, Xbox and TVs, Roku included.

## Set it up

1. Open **Who's watching?** It appears right after you sign in. Later, select the **round picture** at the top right.
2. Choose **Kids**.
3. The first time, choose a **PIN with four digits** and type it a second time. Do not tell your child.

That is all. The screen now shows only what suits kids up to 10 years.

**To go back:** select the round picture, choose your own profile and type the PIN. Going *to* Kids never needs a PIN, and neither does your own profile while Kids is off.

Once there is a PIN, OrphanJelly asks who is watching at every start. If Kids was used last, your profile needs the PIN there too.

## Change the age

In your own profile, open **Settings > Kids mode** (on a TV: **Settings > Kids profile**).

| Choice | Shows for example |
| --- | --- |
| All ages | G, TV-G |
| Up to 7 | also TV-Y7 |
| Up to 10 (normal setting) | also PG, TV-PG |
| Up to 13 | also PG-13, 12 |
| Up to 15 | also TV-14, 15 |
| Up to 17 | also R, TV-MA |

The **Kids** tab at the top of your own profile shows what your child will see.

## A film is missing for my child

Kids mode uses the age ratings stored in Jellyfin. A title **without a rating is hidden**, to be safe. Two ways to fix that:

- Add the rating in Jellyfin: open the title in your web browser, **⋮ > Edit metadata > Parental rating**.
- Or switch on **titles without an age rating** in OrphanJelly's Kids settings. Then your child sees all of them.

## I forgot the PIN

Type a wrong PIN and choose **Forgot the PIN?** Enter the password of the Jellyfin account that is signed in. The PIN is removed and you can choose a new one.

If your account has no password, clear the app's data or reinstall it, and sign in again.

## What it protects, and what it does not

- In Kids, adult titles are gone from the home screen, libraries, search, Multiverse, downloads and "watch together". Settings and movie requests are closed. Nobody can send an adult film to that screen from a phone either.
- It only works **inside OrphanJelly on this one device**. Set it up on each device your child uses. It does not stop other Jellyfin apps, the Jellyfin website, or somebody who reinstalls the app.

**For a lock that counts everywhere**, give your child their own Jellyfin account as well:

1. Open Jellyfin in a web browser and sign in as the owner.
2. Go to **Dashboard > Users**, select **+**, and make an account for your child.
3. Open it, choose **Parental control**, set the highest rating and save.
4. Sign in with that account on your child's devices.
