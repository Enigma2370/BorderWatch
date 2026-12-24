# Border Watch Updater

A small Windows program that installs the latest Border Watch release from GitHub into the WoW AddOns folder. It's built for guildmates who don't want to download and unzip releases by hand.

## Using it
1. Download `BorderWatchUpdater.exe` from the latest release on the Releases page. Put it anywhere you like.
2. Run it. The first time, it looks for your AddOns folder.
   - If it finds one, it asks you to confirm.
   - If it doesn't, paste or drag in the folder. The AddOns folder, its Interface folder, or the game folder all work.
   - It remembers your choice in `BorderWatchUpdater.txt`, saved next to the .exe.
3. Run it again whenever you want to update. It does nothing if you're already up to date. If the game is running, type `/reload` afterwards.

Options (run it from a command prompt):
- `-force` reinstalls even when you're up to date.
- `-choose` picks the AddOns folder again.

Windows may show "Windows protected your PC" the first time, because the program isn't code-signed. Click **More info → Run anyway**.

## What it does, and nothing else
- It only connects to GitHub over HTTPS: `api.github.com` and GitHub's release-file hosts.
- It refuses any zip that isn't a Border Watch release. Every file must sit inside `BorderWatch/`, and the zip can't contain `..`, absolute paths, links, or a version that doesn't match the release. Size limits apply.
- It unpacks the update into `Interface\.BorderWatch-new` first. Then it moves your old copy to `Interface\BorderWatch-backup` and moves the new one into `Interface\AddOns\BorderWatch`. The backup sits outside AddOns, so WoW never loads two copies.
- If a step fails, it puts the old copy back.
- It never deletes anything except its own two folders above, and checks each one's name and location before removing it.
- Your settings are safe. They live in `WTF\...\SavedVariables`, which it never touches.

## Building
It uses only Go's standard library, with no downloads. From this folder:
```
go test ./...
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -o BorderWatchUpdater.exe .
```
The release workflow builds it the same way and attaches it to each release.
