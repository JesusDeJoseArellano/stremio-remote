# Stremio Remote

Browse movies and shows on your iPhone, tap **Play on TV**, and Stremio on your Android TV opens that title. A built-in remote (D-pad, OK, back, play/pause, typing) lets you pick a stream without the TV remote.

How it works: titles come from Cinemeta (Stremio's own catalog). The app talks to the TV over ADB on your Wi-Fi and sends `stremio:///detail/<type>/<id>/<videoId>`, which opens Stremio's stream list for that movie or episode.

## 1. Build the .ipa (free, on GitHub)

1. Create a new **private** repository on github.com.
2. Upload everything in this folder, including the hidden `.github` folder. The easiest way is from a computer: unzip, then drag the folder contents onto the repo's "uploading an existing file" page, or use `git push`.
3. Open the repo's **Actions** tab. The "Build IPA" run starts automatically (or press **Run workflow**). It takes about 3–5 minutes.
4. Open the finished run and download **StremioRemote-ipa** under Artifacts. Unzip it to get `StremioRemote.ipa`.

## 2. Install it on your iPhone

The .ipa is unsigned. A sideloading tool signs it with your Apple ID:

- **Sideloadly** (Windows/Mac): plug in the iPhone, drop in the .ipa, sign in with your Apple ID, press Start.
- **AltStore / SideStore**: open the .ipa from the app.

Then on the iPhone: Settings → General → VPN & Device Management → trust your Apple ID. On iOS 16+ also turn on Settings → Privacy & Security → **Developer Mode**.

With a free Apple ID the app expires after 7 days. Re-sign it with the same tool (AltStore/SideStore can refresh it automatically).

## 3. Set up the TV (once)

1. TV Settings → Device Preferences → About (Google TV: System → About). Click **Android TV OS build** 7 times.
2. Developer options → turn on **USB debugging** (and **Network debugging / ADB over network** if your TV has it).
3. Note the TV's IP address (Settings → Network & Internet → your Wi-Fi).
4. In the app's **TV** tab, enter the IP, keep port 5555, tap **Connect & test**, and on the TV choose **Always allow from this computer**.

Allow "Local Network" access when the iPhone asks.

## Notes

- Your phone and TV must be on the same Wi-Fi network.
- TVs that only offer "Wireless debugging" with a pairing code (no classic USB/network debugging on port 5555) aren't supported.
- Stremio opens the title's stream list. Pick a stream with the Remote tab's arrows and OK.
