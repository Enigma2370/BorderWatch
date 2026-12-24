# Border Watch Updater

A small Windows program for guildmates. It installs and updates Border Watch from this repository's GitHub releases, so nobody has to download and unzip releases by hand.

## Using it
1. Download `BorderWatchUpdater.exe` from the latest release on the Releases page. Put it anywhere you like.
2. Run it. A window opens. It uses Microsoft Edge's app mode, so there are no tabs or address bar.
   - It finds your `World of Warcraft\_forever_\Interface\AddOns` folder by itself. If it doesn't, click **Choose folder…** and pick it, or paste it in. It remembers the folder in `BorderWatchUpdater.txt`, saved next to the .exe.
   - It shows the version you have, the latest version on GitHub, and that release's notes.
3. The buttons:
   - **Update / Install** installs the latest release. When you're already up to date, it shows as **Reinstall**.
   - **Restore** swaps the backup copy with the installed copy.
   - **Delete** deletes the backup copy.
   - **Uninstall** takes Border Watch out of AddOns. It's kept as the backup, so it can be restored.

   If the game is running, restart it after updating.

**Background picture:** the guild picture in `ui/background.jpg` is built in. To use a different one, put `background.png` or `background.jpg` next to the .exe and it's used instead. A wide picture works best. The top part shows clearly in the banner, and the rest fades behind the panels.

Windows may show "Windows protected your PC" the first time, because the program isn't code-signed. Click **More info → Run anyway**. The firewall may also ask once, because it connects to GitHub.

## What it does, and nothing else
- It only connects to GitHub over HTTPS: `api.github.com` and GitHub's release-file hosts.
- The window talks to the program through a small local server. The server listens on `127.0.0.1` only, so nothing outside your PC can reach it. Every address includes a random key that changes on each run, and it only answers requests addressed to that exact local address. Actions also need the key in a request header. Other websites can't trigger it.
- It refuses any zip that isn't a Border Watch release. Every file must sit inside `BorderWatch/`, and the zip can't contain `..`, absolute paths, links, or a version that doesn't match the release. Size limits apply.
- It unpacks into `Interface\.BorderWatch-new` first. Then it moves your old copy to `Interface\BorderWatch-backup` and moves the new one into `Interface\AddOns\BorderWatch`. The backup sits outside AddOns, so WoW never loads two copies.
- If a step fails, it puts the old copy back.
- The only things it ever deletes are its own two folders above, and it checks each one's name and location before removing it.
- Your settings are safe. They live in `WTF\...\SavedVariables`, which it never touches.
- The Edge window uses its own small profile, kept in `%LocalAppData%\BorderWatchUpdater`. When you close the window, the program exits.

## Building
It uses only Go's standard library, with no downloads. From this folder:
```
go test ./...
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags=-H=windowsgui -o BorderWatchUpdater.exe .
```
`go run .` on Linux or macOS prints the window's address, so the window can be worked on in any browser.

The Windows details (icon, name, version and publisher in Properties, and a manifest that runs it as a normal user, never as admin) come from `rsrc_windows_amd64.syso`. Go links it in automatically on Windows builds. To change them, edit `res/mkres.py` (or the icon PNGs in `res/`), run `python3 tools/updater/res/mkres.py`, and commit the new `.syso`.

The release workflow builds it the same way and attaches it to each release.
