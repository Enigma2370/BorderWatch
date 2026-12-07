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
One person at a time cuts a release:
1. Start from the latest `main` (`git pull`), on a new branch.
2. Add a `vX.Y.Z` section at the top of `BorderWatch/CHANGELOG.txt` describing what changed.
3. `python3 tools/release.py patch` (or `minor`, or an explicit `X.Y.Z`). It bumps the version in `VERSION`, `BorderWatch/Core.lua` and `BorderWatch/BorderWatch.toc`, runs every check, commits, tags locally, and builds `dist/BorderWatch-vX.Y.Z.zip` containing the `BorderWatch` folder.
4. Push the branch and open a pull request into `main`.
5. When it's merged, GitHub publishes the release by itself: the workflow in `.github/workflows/release.yml` sees the new `VERSION` on `main` and creates the GitHub release `vX.Y.Z` (the tag, the notes from the CHANGELOG, and the zip). Check the Releases page a minute later.

Don't create releases or push tags by hand; the workflow does it, and it skips any version that is already released. If it ever fails, open the **Actions** tab on GitHub, fix the problem, and use **Run workflow** on the Release workflow to retry.

Version numbers are never reused. We stay on 0.9.x for now (0.9.10 comes after 0.9.9).

## Install (for testing)
Delete any old `BorderWatch` folder, copy the repository's `BorderWatch` folder into `World of Warcraft\_forever_\Interface\AddOns\`, and fully restart the game (a /reload doesn't re-read the `.toc`).
