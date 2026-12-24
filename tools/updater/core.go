// Border Watch Updater: installs the latest Border Watch release from
// GitHub into your World of Warcraft AddOns folder. This file is the part
// that does the work; ui.go is the window, app_*.go starts it.
//
// What it touches, and nothing else:
//   - reads   https://api.github.com/repos/Enigma2370/BorderWatch/releases/latest
//   - downloads that release's BorderWatch-vX.Y.Z.zip
//   - in your AddOns folder's parent (Interface):
//     Interface\.BorderWatch-new     (unpacked here first; removed after)
//     Interface\BorderWatch-backup   (your previous copy, kept until you delete it)
//   - Interface\AddOns\BorderWatch     (replaced by the new copy)
//   - BorderWatchUpdater.txt next to this program (remembers your AddOns folder)
//
// It never deletes anything outside those paths, never touches your saved
// settings (they live in WTF, not AddOns), and refuses any zip that would
// write outside the BorderWatch folder.
package main

import (
	"archive/zip"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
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
	Notes     string
	Published string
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
		Tag       string `json:"tag_name"`
		Body      string `json:"body"`
		Published string `json:"published_at"`
		Assets    []struct {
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
			notes := r.Body
			if len(notes) > 20000 {
				notes = notes[:20000]
			}
			return &release{Tag: r.Tag, AssetName: a.Name, AssetURL: a.URL, Notes: notes, Published: r.Published}, nil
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

const trashPrefix = ".BorderWatch-trash-"

// Test hooks; the real thing otherwise.
var (
	removeAll = forceRemoveAll
	rename    = os.Rename
	settle    = 150 * time.Millisecond
	tries     = 20 // ~3 s of waiting in total
)

// RemoveAll, but first clear read-only flags: on Windows a read-only file
// (e.g. from an old manual unzip) otherwise can't be deleted.
func forceRemoveAll(p string) error {
	filepath.Walk(p, func(path string, info os.FileInfo, err error) error {
		if err == nil && info.Mode()&0o200 == 0 {
			os.Chmod(path, info.Mode()|0o600)
		}
		return nil
	})
	return os.RemoveAll(p)
}

// One of our own folders: exactly where we expect, with one of our names.
func ours(p, iface string) error {
	b := filepath.Base(p)
	if filepath.Dir(p) != iface || (b != newDirName && b != backupName && !strings.HasPrefix(b, trashPrefix)) {
		return fmt.Errorf("refusing to remove %s", p)
	}
	return nil
}

func gone(p string) bool {
	_, err := os.Lstat(p)
	return os.IsNotExist(err)
}

// Remove one of our own folders, after checking it's exactly where we expect.
// Windows keeps a deleted folder in place while anything still has it open
// (an Explorer window, antivirus, the search indexer), and then a new folder
// can't take its name. So wait a moment for it to go, and if it's still
// there, move it aside under a throwaway name (cleared up next time).
func removeOurs(p, iface string) error {
	if err := ours(p, iface); err != nil {
		return err
	}
	if gone(p) {
		return nil
	}
	removeAll(p)
	for i := 0; i < tries && !gone(p); i++ {
		time.Sleep(settle)
		if i%5 == 4 {
			removeAll(p)
		}
	}
	if gone(p) {
		return nil
	}
	t := filepath.Join(iface, fmt.Sprintf("%s%d", trashPrefix, time.Now().UnixNano()))
	if err := renameRetry(p, t); err != nil {
		return fmt.Errorf("couldn't clear %s: something has it open (an Explorer window, antivirus?). Close it and try again", filepath.Base(p))
	}
	return nil
}

// Rename, retrying for a moment while antivirus or Explorer lets go of it.
func renameRetry(from, to string) error {
	var err error
	for i := 0; i < tries; i++ {
		if err = rename(from, to); err == nil {
			return nil
		}
		time.Sleep(settle)
	}
	return err
}

// Leftovers from earlier runs that Windows wouldn't delete at the time.
func cleanTrash(iface string) {
	m, _ := filepath.Glob(filepath.Join(iface, trashPrefix+"*"))
	for _, p := range m {
		if ours(p, iface) == nil {
			removeAll(p)
		}
	}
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
	cleanTrash(iface)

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
		if err := renameRetry(target, backup); err != nil {
			removeOurs(staged, iface)
			return fmt.Errorf("couldn't move the old Border Watch aside: something has a file from it open (the game, an Explorer window, antivirus?). Close it and try again")
		}
	}
	if err := renameRetry(staged, target); err != nil {
		if hadOld {
			renameRetry(backup, target) // put the old one back
		}
		removeOurs(staged, iface)
		return fmt.Errorf("couldn't put the new Border Watch in place: %v", err)
	}
	return nil
}

// ---------------------------------------------------------------- folder memory

func configPath() string { return filepath.Join(exeDir(), configName) }

func loadFolder() string {
	b, err := os.ReadFile(configPath())
	if err != nil {
		return ""
	}
	return normalize(string(b))
}

func saveFolder(p string) error { return os.WriteFile(configPath(), []byte(p+"\n"), 0o644) }

// The saved folder, else the one detected AddOns folder (preferring one that
// already has Border Watch), else "".
func autoFolder() string {
	if p := loadFolder(); p != "" {
		return p
	}
	found := candidates()
	var withBW []string
	for _, c := range found {
		if hasAddon(c) {
			withBW = append(withBW, c)
		}
	}
	if len(withBW) == 1 {
		return withBW[0]
	}
	if len(found) == 1 {
		return found[0]
	}
	return ""
}

func hasAddon(addons string) bool {
	_, err := os.Stat(filepath.Join(addons, addonName, addonName+".toc"))
	return err == nil
}

// ---------------------------------------------------------------- backup / uninstall

func backupPath(addons string) string { return filepath.Join(filepath.Dir(addons), backupName) }

// Version of the backup copy, "" if there is none ("?" if it has no version).
func backupVersion(addons string) string {
	b := backupPath(addons)
	if st, err := os.Stat(b); err != nil || !st.IsDir() {
		return ""
	}
	if v := installedVersion(b); v != "" {
		return v
	}
	return "?"
}

func deleteBackup(addons string) error {
	if !validAddOns(addons) {
		return errors.New("that isn't an AddOns folder")
	}
	cleanTrash(filepath.Dir(addons))
	return removeOurs(backupPath(addons), filepath.Dir(addons))
}

// Uninstall moves Border Watch out of AddOns into the backup slot (replacing
// any older backup), so it can still be restored. Delete backup removes it.
func uninstall(addons string) error {
	if !validAddOns(addons) || !hasAddon(addons) {
		return errors.New("Border Watch isn't installed in that folder")
	}
	iface := filepath.Dir(addons)
	cleanTrash(iface)
	if err := removeOurs(backupPath(addons), iface); err != nil {
		return err
	}
	if err := renameRetry(filepath.Join(addons, addonName), backupPath(addons)); err != nil {
		return fmt.Errorf("couldn't move Border Watch out of AddOns: something has a file from it open (the game, an Explorer window, antivirus?). Close it and try again")
	}
	return nil
}

// Restore puts the backup back into AddOns. Whatever is installed now
// becomes the backup, so the two simply swap.
func restoreBackup(addons string) error {
	if !validAddOns(addons) || backupVersion(addons) == "" {
		return errors.New("there's no backup to restore")
	}
	iface := filepath.Dir(addons)
	target := filepath.Join(addons, addonName)
	backup := backupPath(addons)
	staged := filepath.Join(iface, newDirName)
	cleanTrash(iface)
	if err := removeOurs(staged, iface); err != nil {
		return err
	}
	if err := renameRetry(backup, staged); err != nil {
		return err
	}
	if _, err := os.Stat(target); err == nil {
		if err := renameRetry(target, backup); err != nil {
			renameRetry(staged, backup)
			return fmt.Errorf("couldn't move the current copy aside: %v", err)
		}
	}
	if err := renameRetry(staged, target); err != nil {
		renameRetry(backup, target)
		renameRetry(staged, backup)
		return fmt.Errorf("couldn't put the backup in place: %v", err)
	}
	return nil
}

// ---------------------------------------------------------------- folder browser

type dirEntry struct {
	Name     string `json:"name"`
	Path     string `json:"path"`
	IsAddOns bool   `json:"isAddOns"`
	HasBW    bool   `json:"hasBW"`
}

type listing struct {
	Path   string     `json:"path"`
	Parent string     `json:"parent"`
	Dirs   []dirEntry `json:"dirs"`
	Usable string     `json:"usable"` // the AddOns folder this path means, "" if none
	Error  string     `json:"error,omitempty"`
}

func roots() []dirEntry {
	var out []dirEntry
	if runtime.GOOS == "windows" {
		for d := 'C'; d <= 'Z'; d++ {
			p := string(d) + `:\`
			if _, err := os.Stat(p); err == nil {
				out = append(out, dirEntry{Name: p, Path: p})
			}
		}
	} else {
		out = append(out, dirEntry{Name: "/", Path: "/"})
		if h, err := os.UserHomeDir(); err == nil {
			out = append(out, dirEntry{Name: h, Path: h})
		}
	}
	return out
}

func browse(p string) listing {
	if strings.TrimSpace(p) == "" {
		return listing{Dirs: roots()}
	}
	p = filepath.Clean(strings.Trim(strings.TrimSpace(p), `"`))
	l := listing{Path: p, Usable: normalize(p)}
	if parent := filepath.Dir(p); parent != p {
		l.Parent = parent
	}
	entries, err := os.ReadDir(p)
	if err != nil {
		l.Error = "Can't open this folder."
		return l
	}
	for _, e := range entries {
		if !e.IsDir() || strings.HasPrefix(e.Name(), "$") || strings.HasPrefix(e.Name(), ".") {
			continue
		}
		c := filepath.Join(p, e.Name())
		d := dirEntry{Name: e.Name(), Path: c, IsAddOns: validAddOns(c)}
		if d.IsAddOns {
			d.HasBW = hasAddon(c)
		}
		l.Dirs = append(l.Dirs, d)
		if len(l.Dirs) >= 1000 {
			break
		}
	}
	sort.Slice(l.Dirs, func(i, j int) bool { return strings.ToLower(l.Dirs[i].Name) < strings.ToLower(l.Dirs[j].Name) })
	return l
}
