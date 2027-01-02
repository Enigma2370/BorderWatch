# Working on Border Watch (notes for Claude)

Border Watch is a World of Warcraft addon for the guild <Barrens Border Watch> on WoW: Forever (client 1.60.1, Interface 16001, Classic-era API). Two people work on it together through this repository, each with their own Claude. Read `CONTRIBUTING.md` for the full workflow; the rules that matter most:

## Before any change
- Pull the latest `main` from GitHub first. The other person may have merged work since you last looked.
- Work on a new branch and open a pull request into `main`. Don't commit to `main` directly.

## Layout
- `BorderWatch/` is the addon, exactly as players install it. All `.lua` files, the `.toc`, the player `README.md` and `CHANGELOG.txt` live there.
- `tools/`, `VERSION`, `CONTRIBUTING.md`, this file and `.github/` are developer-only and never ship.

## Checks
- `python3 tools/release.py check` must pass before a pull request: Lua syntax, `.toc` vs files, version consistency, and the mock-client tests in `tools/harness.lua` (needs `texlua`/`texluac` from TeX Live).
- Add a test to `tools/harness.lua` for new behaviour where you can. The mock can't show layout; ask for an in-game check of anything visual.

## Versions and releases
- Never edit version numbers by hand. Write the `vX.Y.Z` section at the top of `BorderWatch/CHANGELOG.txt`, then run `python3 tools/release.py patch` (or an explicit `X.Y.Z`). We stay on 0.9.x: 0.9.10 follows 0.9.9.
- Every release ships ALL addon files: the zip from `tools/release.py` is the whole `BorderWatch` folder, so anyone can do a fresh install from it.
- GitHub releases are published automatically. When a version bump is merged into `main`, `.github/workflows/release.yml` creates release `vX.Y.Z` with the CHANGELOG notes and the zip. Claude sessions can't create GitHub releases or push tags themselves, so don't try; after the merge, check the Releases page (or `gh api repos/Enigma2370/BorderWatch/releases`) to confirm it appeared.

## Game API notes
- Blizzard protects parts of its UI. Never click Blizzard buttons from addon code, and never anchor Border Watch frames to Blizzard's guild window (both caused ADDON_ACTION_BLOCKED errors). Posting to chat and opening Blizzard editors use secure macro buttons laid over our own buttons.
- For anything that must come from a real click (guild chat on Forever, /gremove), use `BW.Secure:Attach(button, macroText, onDone)` from `Secure.lua` in the button's OnEnter.
- Officer-only data (Player notes, strikes, blacklist) is sent only on the OFFICER channel and dropped by anyone who isn't an officer.
- Ranks are customizable per guild: the live setup is `g.rankcfg`, managed by `RankSetup.lua` (apply, save/share as "RC" in a plain-text form) and edited in game in `RanksPage.lua` (Officers > Promotions > Edit ranks). `Ranks.lua` only holds the Barrens Border Watch example (`BW.RankPreset`) and the strike settings; code reads the live tables in `BW.RankConfig`. Don't hard-code rank names in code.
- Guild sync goes through `Comm.lua` (throttled queue, about one message a second). Small control messages pass `urgent = true` to `Comm:Send`.
- Raiding > Reserves (`Reserves.lua`) deliberately does not use `Comm.lua`: people without the addon must be able to do everything, inside the raid. It works by whispers, raid chat and /roll, with its own send queue that waits out boss fights. Its chat wording is parsed by other clients (`OnKeeperReply`, `OnGroupChat`), so change both sides together.
