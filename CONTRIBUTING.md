# Working on Border Watch together

The addon is the `BorderWatch/` folder; that folder is exactly what players install. `tools/`, `VERSION` and this file are for developers and are not shipped.

## Day to day
1. `git pull` on `main` before you start.
2. Make a branch for each change: `git checkout -b short-description`.
3. Commit, push the branch, and open a pull request into `main`. The other person looks it over and merges. Small, focused pull requests are easier to review and to undo.
4. Don't edit the version number by hand. It lives in `VERSION` and the release tool copies it into `BorderWatch/Core.lua` and `BorderWatch/BorderWatch.toc`.

## Before you open a pull request
`python3 tools/release.py check` runs the Lua syntax check, the `.toc` and version consistency checks, and the mock-client tests. It needs `texluac` and `texlua` (Lua 5.1 tools). The mock tests catch logic errors but can't show how a window looks, so test layout changes in the game.

## Releasing
One person at a time cuts a release, after the changes are merged:
1. Add a `vX.Y.Z` section at the top of `BorderWatch/CHANGELOG.txt` describing what changed.
2. `python3 tools/release.py patch` (or `minor`, or an explicit `X.Y.Z`). It bumps the version, runs the checks, commits, tags, and builds `dist/BorderWatch-vX.Y.Z.zip` containing the `BorderWatch` folder.
3. Push the commit and the tag, then attach the zip to a GitHub Release so everyone downloads the same file.

Version numbers are never reused.

## Install (for testing)
Delete any old `BorderWatch` folder, copy the repository's `BorderWatch` folder into `World of Warcraft\_forever_\Interface\AddOns\`, and fully restart the game (a /reload doesn't re-read the `.toc`).
