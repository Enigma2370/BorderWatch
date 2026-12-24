// Border Watch Updater: installs the latest Border Watch release from
// GitHub into your World of Warcraft AddOns folder.
//
// What it touches, and nothing else:
//   - reads   https://api.github.com/repos/Enigma2370/BorderWatch/releases/latest
//   - downloads that release's BorderWatch-vX.Y.Z.zip
//   - in your AddOns folder's parent (Interface):
//       Interface\.BorderWatch-new     (unpacked here first; removed after)
//       Interface\BorderWatch-backup   (your previous copy, kept until the next update)
//   - Interface\AddOns\BorderWatch     (replaced by the new copy)
//   - BorderWatchUpdater.txt next to this program (remembers your AddOns folder)
//
// It never deletes anything outside those paths, never touches your saved
// settings (they live in WTF, not AddOns), and refuses any zip that would
// write outside the BorderWatch folder.
//
// Build (from tools/updater):  GOOS=windows GOARCH=amd64 go build -trimpath -o BorderWatchUpdater.exe
package main

import (
	"archive/zip"
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"time"
)

const (
	repo        = "Enigma2370/BorderWatch"
	addonName   = "BorderWatch"
	configName  = "BorderWatchUpdater.txt"
	newDirName  = ".BorderWatch-new"
	backupName  = "BorderWatch-backup"
	maxDownload = 20 << 20 // 20 MB: releases are ~150 KB
	maxUnpacked = 50 << 20 // 50 MB total once unpacked
	maxFiles    = 2000
)

var assetRe = regexp.MustCompile(`^BorderWatch-v\d+(\.\d+)*\.zip$`)
var versionRe = regexp.MustCompile(`(?m)^##\s*Version:\s*(\S+)`)

// Only these hosts are ever contacted (GitHub's API, and where release files are served from).
var allowedHosts = map[string]bool{
	"api.github.com":                        true,
	"github.com":                            true,
	"objects.githubusercontent.com":         true,
	"release-assets.githubusercontent.com":  true,
	"github-releases.githubusercontent.com": true,
}

var in = bufio.NewReader(os.Stdin)

func main() {
	force := flag.Bool("force", false, "reinstall even if you already have the latest version")
	pick := flag.Bool("choose", false, "choose the AddOns folder again")
	flag.Parse()

	fmt.Println("Border Watch Updater")
	fmt.Println("====================")
	err := run(*force, *pick)
	if err != nil {
		fmt.Println()
		fmt.Println("Nothing was changed: " + err.Error())
	}
	if runtime.GOOS == "windows" {
		fmt.Println()
		fmt.Print("Press Enter to close.")
		in.ReadString('\n')
	}
	if err != nil {
		os.Exit(1)
	}
}

func run(force, pick bool) error {
	addons, err := findAddOns(pick)
	if err != nil {
		return err
	}
	fmt.Println("AddOns folder:", addons)

	installed := installedVersion(filepath.Join(addons, addonName))
	if installed == "" {
		fmt.Println("Installed: none")
	} else {
		fmt.Println("Installed: v" + installed)
	}

	fmt.Println("Checking GitHub for the latest release...")
	rel, err := latestRelease()
	if err != nil {
		return err
	}
	latest := strings.TrimPrefix(rel.Tag, "v")
	fmt.Println("Latest:    v" + latest)
	if installed == latest && !force {
		fmt.Println()
		fmt.Println("You're up to date.")
		return nil
	}

	fmt.Println("Downloading " + rel.AssetName + "...")
	data, err := download(rel.AssetURL)
	if err != nil {
		return err
	}
	if err := install(addons, data, latest); err != nil {
		return err
	}
	fmt.Println()
	fmt.Println("Done: Border Watch v" + latest + " is installed.")
	fmt.Println("If the game is running, type /reload (your settings are kept).")
	return nil
}

// ---------------------------------------------------------------- AddOns folder

func exeDir() string {
	exe, err := os.Executable()
	if err != nil {
		return "."
	}
	return filepath.Dir(exe)
}

// An AddOns folder is a folder named AddOns inside a folder named Interface.
func validAddOns(p string) bool {
	st, err := os.Stat(p)
	if err != nil || !st.IsDir() {
		return false
	}
	return strings.EqualFold(filepath.Base(p), "AddOns") &&
		strings.EqualFold(filepath.Base(filepath.Dir(p)), "Interface")
}

// Accepts the AddOns folder, its Interface folder, a game folder (_retail_
// etc.) or the World of Warcraft folder itself, as pasted or dragged in.
func normalize(p string) string {
	p = strings.TrimSpace(strings.Trim(strings.TrimSpace(p), `"`))
	if p == "" {
		return ""
	}
	p = filepath.Clean(p)
	for _, c := range []string{p, filepath.Join(p, "AddOns"), filepath.Join(p, "Interface", "AddOns")} {
		if validAddOns(c) {
			return c
		}
	}
	if found := scanGameDir(p); len(found) == 1 {
		return found[0]
	}
	return ""
}

// AddOns folders one level down: World of Warcraft\<_retail_ / _classic_ / ...>\Interface\AddOns
func scanGameDir(root string) []string {
	var out []string
	entries, err := os.ReadDir(root)
	if err != nil {
		return nil
	}
	for _, e := range entries {
		if e.IsDir() {
			c := filepath.Join(root, e.Name(), "Interface", "AddOns")
			if validAddOns(c) {
				out = append(out, c)
			}
		}
	}
	return out
}

func candidates() []string {
	var roots []string
	if runtime.GOOS == "windows" {
		for d := 'C'; d <= 'Z'; d++ {
			drive := string(d) + `:\`
			if _, err := os.Stat(drive); err != nil {
				continue
			}
			for _, sub := range []string{
				`Program Files (x86)\World of Warcraft`, `Program Files\World of Warcraft`,
				`World of Warcraft`, `Games\World of Warcraft`, `Blizzard\World of Warcraft`,
				`Battle.net\World of Warcraft`,
			} {
				roots = append(roots, filepath.Join(drive, sub))
			}
		}
	}
	seen := map[string]bool{}
	var out []string
	for _, r := range roots {
		for _, c := range scanGameDir(r) {
			if !seen[strings.ToLower(c)] {
				seen[strings.ToLower(c)] = true
				out = append(out, c)
			}
		}
	}
	return out
}

func ask(prompt string) string {
	fmt.Print(prompt)
	s, _ := in.ReadString('\n')
	return strings.TrimSpace(s)
}

func findAddOns(pick bool) (string, error) {
	cfg := filepath.Join(exeDir(), configName)
	if !pick {
		if b, err := os.ReadFile(cfg); err == nil {
			if p := normalize(string(b)); p != "" {
				return p, nil
			}
		}
	}
	var choice string
	found := candidates()
	// prefer the one that already has Border Watch
	var withBW []string
	for _, c := range found {
		if _, err := os.Stat(filepath.Join(c, addonName, addonName+".toc")); err == nil {
			withBW = append(withBW, c)
		}
	}
	if len(withBW) == 1 {
		found = withBW
	}
	switch {
	case len(found) == 1:
		a := ask("Found " + found[0] + "\nInstall Border Watch here? [Y/n] ")
		if a == "" || strings.HasPrefix(strings.ToLower(a), "y") {
			choice = found[0]
		}
	case len(found) > 1:
		fmt.Println("Found these AddOns folders:")
		for i, c := range found {
			fmt.Printf("  %d) %s\n", i+1, c)
		}
		a := ask("Type the number of the one WoW Forever uses (or Enter to type a folder): ")
		var n int
		if _, err := fmt.Sscanf(a, "%d", &n); err == nil && n >= 1 && n <= len(found) {
			choice = found[n-1]
		}
	}
	for choice == "" {
		a := ask("Paste or drag in your WoW Forever AddOns folder (…\\Interface\\AddOns), or Enter to quit:\n> ")
		if a == "" {
			return "", errors.New("no AddOns folder chosen")
		}
		if choice = normalize(a); choice == "" {
			fmt.Println("That isn't an Interface\\AddOns folder (or a game folder with exactly one). Try again.")
		}
	}
	if err := os.WriteFile(cfg, []byte(choice+"\n"), 0o644); err != nil {
		fmt.Println("(Couldn't remember this folder for next time: " + err.Error() + ")")
	}
	return choice, nil
}

func installedVersion(dir string) string {
	b, err := os.ReadFile(filepath.Join(dir, addonName+".toc"))
	if err != nil {
		return ""
	}
	m := versionRe.FindSubmatch(b)
	if m == nil {
		return ""
	}
	return strings.TrimPrefix(string(m[1]), "v")
}

// ---------------------------------------------------------------- GitHub

type release struct {
	Tag       string
	AssetName string
	AssetURL  string
}

var client = &http.Client{
	Timeout: 60 * time.Second,
	CheckRedirect: func(req *http.Request, via []*http.Request) error {
		if len(via) > 5 {
			return errors.New("too many redirects")
		}
		return checkURL(req.URL)
	},
}

func checkURL(u *url.URL) error {
	if u.Scheme != "https" || !allowedHosts[strings.ToLower(u.Hostname())] {
		return fmt.Errorf("refusing to download from %s", u.Host)
	}
	return nil
}

func get(raw string, limit int64) ([]byte, error) {
	u, err := url.Parse(raw)
	if err != nil {
		return nil, err
	}
	if err := checkURL(u); err != nil {
		return nil, err
	}
	req, _ := http.NewRequest("GET", raw, nil)
	req.Header.Set("User-Agent", "BorderWatchUpdater")
	req.Header.Set("Accept", "application/vnd.github+json, application/octet-stream")
	resp, err := client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("couldn't reach GitHub (%v)", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("GitHub answered %s", resp.Status)
	}
	b, err := io.ReadAll(io.LimitReader(resp.Body, limit+1))
	if err != nil {
		return nil, err
	}
	if int64(len(b)) > limit {
		return nil, errors.New("download is far bigger than a Border Watch release")
	}
	return b, nil
}

func latestRelease() (*release, error) {
	b, err := get("https://api.github.com/repos/"+repo+"/releases/latest", 1<<20)
	if err != nil {
		return nil, err
	}
	var r struct {
		Tag    string `json:"tag_name"`
		Assets []struct {
			Name string `json:"name"`
			URL  string `json:"browser_download_url"`
		} `json:"assets"`
	}
	if err := json.Unmarshal(b, &r); err != nil {
		return nil, errors.New("couldn't read GitHub's answer")
	}
	if !regexp.MustCompile(`^v\d+(\.\d+)*$`).MatchString(r.Tag) {
		return nil, fmt.Errorf("unexpected release name %q", r.Tag)
	}
	for _, a := range r.Assets {
		if assetRe.MatchString(a.Name) {
			return &release{Tag: r.Tag, AssetName: a.Name, AssetURL: a.URL}, nil
		}
	}
	return nil, errors.New("the latest release has no BorderWatch zip")
}

func download(u string) ([]byte, error) { return get(u, maxDownload) }

// ---------------------------------------------------------------- install

// Checks every entry before anything is written: each must be a plain file
// or folder under BorderWatch/, with no "..", absolute paths or links, and
// the .toc inside must carry the version we expect.
func checkZip(data []byte, want string) (*zip.Reader, error) {
	zr, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		return nil, errors.New("the download isn't a valid zip")
	}
	if len(zr.File) == 0 || len(zr.File) > maxFiles {
		return nil, errors.New("the zip doesn't look like a Border Watch release")
	}
	var total uint64
	hasToc := false
	for _, f := range zr.File {
		name := f.Name
		clean := path.Clean(name)
		if strings.Contains(name, `\`) || strings.HasPrefix(name, "/") || strings.Contains(name, ":") ||
			clean != strings.TrimSuffix(name, "/") || (clean != addonName && !strings.HasPrefix(clean, addonName+"/")) {
			return nil, fmt.Errorf("the zip has an unexpected file %q", name)
		}
		for _, part := range strings.Split(clean, "/") {
			if part == ".." || part == "." || part == "" {
				return nil, fmt.Errorf("the zip has an unexpected file %q", name)
			}
		}
		mode := f.Mode()
		if !mode.IsRegular() && !mode.IsDir() {
			return nil, fmt.Errorf("the zip has a link or special file %q", name)
		}
		total += f.UncompressedSize64
		if total > maxUnpacked {
			return nil, errors.New("the zip unpacks far bigger than a Border Watch release")
		}
		if clean == addonName+"/"+addonName+".toc" {
			rc, err := f.Open()
			if err != nil {
				return nil, err
			}
			b, _ := io.ReadAll(io.LimitReader(rc, 1<<20))
			rc.Close()
			m := versionRe.FindSubmatch(b)
			if m == nil || strings.TrimPrefix(string(m[1]), "v") != want {
				return nil, errors.New("the zip's version doesn't match the release")
			}
			hasToc = true
		}
	}
	if !hasToc {
		return nil, errors.New("the zip has no BorderWatch.toc")
	}
	return zr, nil
}

func unpack(zr *zip.Reader, dest string) error {
	for _, f := range zr.File {
		rel := strings.TrimPrefix(path.Clean(f.Name), addonName)
		target := filepath.Join(dest, filepath.FromSlash(rel))
		// belt and braces: never outside dest
		if r, err := filepath.Rel(dest, target); err != nil || strings.HasPrefix(r, "..") {
			return fmt.Errorf("refusing to write %q", f.Name)
		}
		if f.Mode().IsDir() {
			if err := os.MkdirAll(target, 0o755); err != nil {
				return err
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		rc, err := f.Open()
		if err != nil {
			return err
		}
		out, err := os.OpenFile(target, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o644)
		if err != nil {
			rc.Close()
			return err
		}
		_, err = io.Copy(out, io.LimitReader(rc, maxUnpacked))
		rc.Close()
		if cerr := out.Close(); err == nil {
			err = cerr
		}
		if err != nil {
			return err
		}
	}
	return nil
}

// Remove one of our own folders, after checking it's exactly where we expect.
func removeOurs(p, iface string) error {
	if filepath.Dir(p) != iface {
		return fmt.Errorf("refusing to remove %s", p)
	}
	b := filepath.Base(p)
	if b != newDirName && b != backupName {
		return fmt.Errorf("refusing to remove %s", p)
	}
	return os.RemoveAll(p)
}

func install(addons string, data []byte, version string) error {
	zr, err := checkZip(data, version)
	if err != nil {
		return err
	}
	iface := filepath.Dir(addons)
	target := filepath.Join(addons, addonName)
	staged := filepath.Join(iface, newDirName)
	backup := filepath.Join(iface, backupName)

	if err := removeOurs(staged, iface); err != nil {
		return err
	}
	if err := unpack(zr, staged); err != nil {
		removeOurs(staged, iface)
		return fmt.Errorf("couldn't unpack the update (%v)", err)
	}

	hadOld := false
	if _, err := os.Stat(target); err == nil {
		hadOld = true
		if err := removeOurs(backup, iface); err != nil {
			removeOurs(staged, iface)
			return err
		}
		if err := os.Rename(target, backup); err != nil {
			removeOurs(staged, iface)
			return fmt.Errorf("couldn't move the old Border Watch aside (is a file from it open?): %v", err)
		}
	}
	if err := os.Rename(staged, target); err != nil {
		if hadOld {
			os.Rename(backup, target) // put the old one back
		}
		removeOurs(staged, iface)
		return fmt.Errorf("couldn't put the new Border Watch in place: %v", err)
	}
	if hadOld {
		fmt.Println("Your previous copy is kept in " + backup)
	}
	return nil
}
