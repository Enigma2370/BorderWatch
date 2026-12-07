# Border Watch

Guild addon for <Barrens Border Watch> on WoW: Forever (1.60.1).

The addon itself is the **`BorderWatch`** folder. Everything else in this repository (`tools/`, `VERSION`, `CONTRIBUTING.md`) is for developers and is not part of the install.

## Install
**Easiest:** download the zip from the latest release on the [Releases page](https://github.com/Enigma2370/BorderWatch/releases). It contains just the `BorderWatch` folder.

**From the code:** click **Code > Download ZIP**, open it, and take the `BorderWatch` folder out of `BorderWatch-main`.

Then:
1. Delete any old `BorderWatch` folder in `World of Warcraft\_forever_\Interface\AddOns\`.
2. Copy the `BorderWatch` folder there. The path should end in `AddOns\BorderWatch\BorderWatch.toc`.
3. Fully restart the game (a /reload doesn't pick up a changed .toc file).

Everyone in the guild needs the addon for syncing to work. What the addon does is described in [BorderWatch/README.md](BorderWatch/README.md), and what changed in each version in [BorderWatch/CHANGELOG.txt](BorderWatch/CHANGELOG.txt).

## Repository layout
| Path | What it is |
|---|---|
| `BorderWatch/` | The addon: `.lua` files, `BorderWatch.toc`, the player README and CHANGELOG |
| `VERSION` | The version number. `tools/release.py` copies it into `Core.lua` and the `.toc` |
| `tools/release.py` | Checks and releases (see below) |
| `tools/harness.lua` | Mock game client the tests run against |
| `CONTRIBUTING.md` | How we work together: branches, pull requests, releases |
| `CLAUDE.md` | Working rules for Claude sessions on this repo |
| `.github/workflows/release.yml` | Publishes the GitHub release when a new version reaches `main` |

## Version control (for developers)
Every shipped version is a commit plus a tag (`v0.9.0`, `v0.9.1`, ...).

- `python3 tools/release.py status` shows the current version, the last tag and uncommitted changes.
- `python3 tools/release.py check` runs the Lua syntax check, the .toc and version consistency checks and the mock-client tests. It needs `texluac` and `texlua` (Lua tools that come with TeX Live).
- `python3 tools/release.py patch` (or `minor`, or an explicit `X.Y.Z`) cuts a release. Write the new `vX.Y.Z` section at the top of `BorderWatch/CHANGELOG.txt` first. The tool bumps the version everywhere, runs every check, commits, tags, and builds `dist/BorderWatch-vX.Y.Z.zip` containing the `BorderWatch` folder.
- A version number is never reused.
- Publishing is automatic: when a version bump is merged into `main`, the Release workflow (`.github/workflows/release.yml`) creates the GitHub release with the zip attached. See `CONTRIBUTING.md`.
