#!/usr/bin/env python3
"""BorderWatch release tool. One command per shipped version.

  python3 tools/release.py status           where are we?
  python3 tools/release.py check            syntax + tests + consistency, no changes
  python3 tools/release.py patch|minor|X.Y.Z   cut a release
  python3 tools/release.py package          (GitHub workflow) zip + notes for VERSION

A release:
  1. needs a "vX.Y.Z" section at the top of BorderWatch/CHANGELOG.txt
  2. bumps VERSION, BorderWatch/Core.lua (BW.version) and the .toc together
  3. runs every check (Lua syntax, .toc vs files, mock-client tests)
  4. commits everything and creates the annotated git tag vX.Y.Z
  5. builds dist/BorderWatch-vX.Y.Z.zip containing EVERY addon file
  6. copies the zip (and a fresh unzipped BorderWatch folder) to $BW_OUT
     (default /mnt/user-data/outputs) without touching older zips

A version number is never reused: if the tag exists, the release stops.

Publishing: when a VERSION change reaches main on GitHub, the workflow in
.github/workflows/release.yml creates the GitHub release vX.Y.Z (tag,
notes from the CHANGELOG, and the zip). Nobody creates releases by hand.
"""
import os, re, shutil, subprocess, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "BorderWatch")  # the addon folder players install
os.chdir(ROOT)
OUT = os.environ.get("BW_OUT", "/mnt/user-data/outputs")
DOCS = ["README.md", "CHANGELOG.txt", "BorderWatch.toc"]  # shipped with the addon (CONTRIBUTING.md is repo-only)

def sh(*a, check=True, capture=True):
    r = subprocess.run(a, capture_output=capture, text=True)
    if check and r.returncode:
        sys.exit(f"command failed: {' '.join(a)}\n{r.stdout}{r.stderr}")
    return r.stdout.strip() if capture else ""

def read(p): return open(p, encoding="utf-8").read()
def write(p, s): open(p, "w", encoding="utf-8").write(s)

def A(name):
    """Path of a file inside the addon folder."""
    return os.path.join("BorderWatch", name)

def current():
    return read("VERSION").strip()

def toc_files():
    return [l.strip() for l in read(A("BorderWatch.toc")).splitlines() if l.strip().endswith(".lua")]

def addon_files():
    return sorted(set(toc_files() + DOCS))

def bump(v, how):
    a, b, c = map(int, v.split("."))
    if how == "patch": return f"{a}.{b}.{c+1}"
    if how == "minor": return f"{a}.{b+1}.0"
    if re.fullmatch(r"\d+\.\d+\.\d+", how): return how
    sys.exit("give patch, minor or an explicit X.Y.Z")

def vkey(v): return tuple(map(int, v.split(".")))

def changelog_top():
    m = re.search(r"^v(\d+\.\d+\.\d+)", read(A("CHANGELOG.txt")), re.M)
    return m.group(1) if m else None

def problems(run_lua=True):
    """Everything that would make a release wrong. run_lua=False skips the
    Lua syntax check and tests (the GitHub workflow has no texlua)."""
    bad = []
    v = current()
    core = re.search(r'BW\.version = "([^"]+)"', read(A("Core.lua")))
    toc = re.search(r"## Version:\s*(\S+)", read(A("BorderWatch.toc")))
    if not core or core.group(1) != v: bad.append(f"Core.lua version {core and core.group(1)} != VERSION {v}")
    if not toc or toc.group(1) != v: bad.append(f"toc version {toc and toc.group(1)} != VERSION {v}")
    if changelog_top() != v: bad.append(f"CHANGELOG top entry is v{changelog_top()}, expected v{v}")
    listed = set(toc_files())
    on_disk = {f for f in os.listdir(ADDON) if f.endswith(".lua")}
    for f in sorted(listed - on_disk): bad.append(f"{f} is in the .toc but missing")
    for f in sorted(on_disk - listed): bad.append(f"{f} exists but is not in the .toc")
    for f in DOCS:
        if not os.path.exists(A(f)): bad.append(f"{f} missing")
    stray = [f for f in os.listdir(ROOT) if f.endswith(".lua") or f.endswith(".toc")]
    for f in stray: bad.append(f"{f} is outside the BorderWatch folder")
    if not run_lua:
        return bad
    for f in sorted(on_disk):
        r = subprocess.run(["texluac", "-p", A(f)], capture_output=True, text=True)
        if r.returncode: bad.append(f"syntax error in {f}: {r.stderr.strip()}")
    h = subprocess.run(["texlua", "tools/harness.lua"], capture_output=True, text=True)
    if h.returncode:
        fails = [l for l in h.stdout.splitlines() if l.startswith("FAIL") or "passed" in l]
        bad.append("tests failed: " + "; ".join(fails[:6]))
    return bad

def report(bad, lua=True):
    if bad:
        print("CHECKS FAILED:"); [print("  -", b) for b in bad]
    else:
        print("All checks passed (syntax, .toc, version consistency, tests)." if lua
              else "Version and file checks passed (Lua tests are run by whoever cuts the release).")
    return not bad

def status():
    tags = sh("git", "tag", "--sort=-v:refname").splitlines()
    dirty = sh("git", "status", "--short").splitlines()
    print(f"VERSION file : {current()}")
    print(f"last release : {tags[0] if tags else 'none'}")
    print(f"changelog top: v{changelog_top()}")
    print(f"uncommitted  : {len(dirty)} file(s)" + ("" if not dirty else "  (" + ", ".join(l[3:] for l in dirty[:8]) + ")"))
    print("releases     : " + ", ".join(reversed(tags)))

def build_zip(v):
    os.makedirs("dist", exist_ok=True)
    path = f"dist/BorderWatch-v{v}.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for f in addon_files():
            z.write(A(f), f"BorderWatch/{f}")
    with zipfile.ZipFile(path) as z:
        names = {n.split("/", 1)[1] for n in z.namelist() if "/" in n}
    missing = set(addon_files()) - names
    if missing: sys.exit(f"zip is missing {missing}")
    return path

def release(how):
    v = current()
    nv = bump(v, how)
    if vkey(nv) <= vkey(v) and nv != v:
        sys.exit(f"{nv} is not newer than {v}")
    if sh("git", "tag", "-l", f"v{nv}"):
        sys.exit(f"v{nv} already exists. Versions are never reused; bump again.")
    # Core/toc/VERSION move together
    write("VERSION", nv + "\n")
    write(A("Core.lua"), re.sub(r'BW\.version = "[^"]+"', f'BW.version = "{nv}"', read(A("Core.lua")), count=1))
    write(A("BorderWatch.toc"), re.sub(r"## Version:.*", f"## Version: {nv}", read(A("BorderWatch.toc")), count=1))
    if not report(problems()):
        print("Release stopped. VERSION/Core/toc were bumped; fix the problem and run again with", nv)
        sys.exit(1)
    sh("git", "add", "-A")
    msg = f"Release v{nv}"
    trailer = os.environ.get("BW_COMMIT_TRAILER", "").strip()
    if trailer:
        msg += "\n\n" + trailer
    sh("git", "commit", "-m", msg)
    sh("git", "tag", "-a", f"v{nv}", "-m", f"v{nv}")
    path = build_zip(nv)
    print("built", path)
    if os.path.isdir(OUT):
        shutil.copy(path, OUT)
        folder = os.path.join(OUT, "BorderWatch")
        shutil.rmtree(folder, ignore_errors=True)
        os.makedirs(folder)
        for f in addon_files(): shutil.copy(A(f), folder)
        print("copied to", OUT)
    print(f"Released v{nv}.")

def notes(v):
    """The CHANGELOG section for v, plus install steps (GitHub release text)."""
    m = re.search(r"^v" + re.escape(v) + r"\n=+\n(.*?)(?:\n=+\n|\Z)", read(A("CHANGELOG.txt")), re.S | re.M)
    body = m.group(1).strip() if m else "See BorderWatch/CHANGELOG.txt."
    return (body + "\n\n**Install:** download `BorderWatch-v" + v + ".zip` below, delete any old `BorderWatch` "
            "folder in `World of Warcraft\\_forever_\\Interface\\AddOns\\`, unzip it there, and fully restart the game.\n")

def package():
    """Used by the GitHub release workflow: verify, then build the zip and
    the release notes for the current VERSION into dist/."""
    v = current()
    if not report(problems(run_lua=False), lua=False):
        sys.exit(1)
    path = build_zip(v)
    write("dist/notes.md", notes(v))
    print(path)

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status": status()
    elif cmd == "check": sys.exit(0 if report(problems()) else 1)
    elif cmd == "package": package()
    else: release(cmd)
