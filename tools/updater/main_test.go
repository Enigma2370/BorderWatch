package main

import (
	"archive/zip"
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func mkzip(t *testing.T, files map[string]string) []byte {
	t.Helper()
	var buf bytes.Buffer
	w := zip.NewWriter(&buf)
	for name, body := range files {
		f, err := w.Create(name)
		if err != nil {
			t.Fatal(err)
		}
		f.Write([]byte(body))
	}
	w.Close()
	return buf.Bytes()
}

func good(v string) map[string]string {
	return map[string]string{
		"BorderWatch/BorderWatch.toc": "## Interface: 16001\n## Version: " + v + "\nCore.lua\n",
		"BorderWatch/Core.lua":        "-- core " + v,
	}
}

func setup(t *testing.T) (addons string) {
	root := t.TempDir()
	addons = filepath.Join(root, "Interface", "AddOns")
	os.MkdirAll(filepath.Join(addons, "OtherAddon"), 0o755)
	os.WriteFile(filepath.Join(addons, "OtherAddon", "x.lua"), []byte("keep"), 0o644)
	return addons
}

func TestRejectsBadZips(t *testing.T) {
	bad := map[string]map[string]string{
		"zip slip":      {"BorderWatch/BorderWatch.toc": "## Version: 1.0\n", "BorderWatch/../../evil.exe": "x"},
		"outside":       {"BorderWatch/BorderWatch.toc": "## Version: 1.0\n", "Other/x.lua": "x"},
		"absolute":      {"BorderWatch/BorderWatch.toc": "## Version: 1.0\n", "/etc/x": "x"},
		"backslash":     {"BorderWatch/BorderWatch.toc": "## Version: 1.0\n", `BorderWatch\..\x`: "x"},
		"drive":         {"BorderWatch/BorderWatch.toc": "## Version: 1.0\n", "BorderWatch/C:x": "x"},
		"no toc":        {"BorderWatch/Core.lua": "x"},
		"wrong version": {"BorderWatch/BorderWatch.toc": "## Version: 0.9\n"},
	}
	for name, files := range bad {
		if _, err := checkZip(mkzip(t, files), "1.0"); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	if _, err := checkZip([]byte("not a zip"), "1.0"); err == nil {
		t.Error("garbage accepted")
	}
	if _, err := checkZip(mkzip(t, good("1.0")), "1.0"); err != nil {
		t.Errorf("good zip rejected: %v", err)
	}
}

func TestInstallFreshAndUpdate(t *testing.T) {
	addons := setup(t)
	if err := install(addons, mkzip(t, good("0.9.27")), "0.9.27"); err != nil {
		t.Fatal(err)
	}
	if v := installedVersion(filepath.Join(addons, "BorderWatch")); v != "0.9.27" {
		t.Fatalf("installed %q", v)
	}
	// an old file that the new release no longer has must not linger
	os.WriteFile(filepath.Join(addons, "BorderWatch", "Old.lua"), []byte("old"), 0o644)
	if err := install(addons, mkzip(t, good("0.9.28")), "0.9.28"); err != nil {
		t.Fatal(err)
	}
	if v := installedVersion(filepath.Join(addons, "BorderWatch")); v != "0.9.28" {
		t.Fatalf("updated to %q", v)
	}
	if _, err := os.Stat(filepath.Join(addons, "BorderWatch", "Old.lua")); err == nil {
		t.Error("stale file left in the new install")
	}
	iface := filepath.Dir(addons)
	if v := installedVersion(filepath.Join(iface, "BorderWatch-backup")); v != "0.9.27" {
		t.Errorf("backup has %q", v)
	}
	if _, err := os.Stat(filepath.Join(iface, ".BorderWatch-new")); err == nil {
		t.Error("staging folder left behind")
	}
	if b, _ := os.ReadFile(filepath.Join(addons, "OtherAddon", "x.lua")); string(b) != "keep" {
		t.Error("another addon was touched")
	}
	// backup lives outside AddOns, so WoW never sees two copies
	entries, _ := os.ReadDir(addons)
	for _, e := range entries {
		if strings.HasPrefix(e.Name(), "BorderWatch") && e.Name() != "BorderWatch" {
			t.Errorf("extra folder in AddOns: %s", e.Name())
		}
	}
}

func TestBadZipChangesNothing(t *testing.T) {
	addons := setup(t)
	install(addons, mkzip(t, good("0.9.27")), "0.9.27")
	evil := good("0.9.28")
	evil["BorderWatch/../../../evil.txt"] = "x"
	if err := install(addons, mkzip(t, evil), "0.9.28"); err == nil {
		t.Fatal("bad zip installed")
	}
	if v := installedVersion(filepath.Join(addons, "BorderWatch")); v != "0.9.27" {
		t.Errorf("install changed to %q", v)
	}
}

func TestRemoveOursOnlyRemovesOurFolders(t *testing.T) {
	addons := setup(t)
	iface := filepath.Dir(addons)
	if err := removeOurs(addons, iface); err == nil {
		t.Error("would remove AddOns")
	}
	if err := removeOurs(filepath.Join(addons, "OtherAddon"), iface); err == nil {
		t.Error("would remove another addon")
	}
}

func TestNormalize(t *testing.T) {
	addons := setup(t)
	iface := filepath.Dir(addons)
	game := filepath.Dir(iface)
	for _, p := range []string{addons, iface, game, `"` + addons + `"`, " " + addons + " "} {
		if got := normalize(p); got != addons {
			t.Errorf("normalize(%q) = %q", p, got)
		}
	}
	// World of Warcraft folder with one game folder below it
	wow := t.TempDir()
	a := filepath.Join(wow, "_forever_", "Interface", "AddOns")
	os.MkdirAll(a, 0o755)
	if got := normalize(wow); got != a {
		t.Errorf("normalize(wow) = %q", got)
	}
	if normalize(t.TempDir()) != "" {
		t.Error("accepted a random folder")
	}
}

func TestOnlyGitHubHosts(t *testing.T) {
	if _, err := get("https://example.com/x.zip", 10); err == nil {
		t.Error("would download from example.com")
	}
	if _, err := get("http://github.com/x.zip", 10); err == nil {
		t.Error("would download over plain http")
	}
}

func TestUninstallRestoreDelete(t *testing.T) {
	addons := setup(t)
	install(addons, mkzip(t, good("0.9.27")), "0.9.27")
	install(addons, mkzip(t, good("0.9.28")), "0.9.28")
	if backupVersion(addons) != "0.9.27" {
		t.Fatalf("backup %q", backupVersion(addons))
	}
	// restore swaps the two
	if err := restoreBackup(addons); err != nil {
		t.Fatal(err)
	}
	if v := installedVersion(filepath.Join(addons, "BorderWatch")); v != "0.9.27" || backupVersion(addons) != "0.9.28" {
		t.Fatalf("after restore: installed %q backup %q", v, backupVersion(addons))
	}
	// uninstall keeps it as the backup
	if err := uninstall(addons); err != nil {
		t.Fatal(err)
	}
	if hasAddon(addons) || backupVersion(addons) != "0.9.27" {
		t.Fatalf("after uninstall: has %v backup %q", hasAddon(addons), backupVersion(addons))
	}
	if err := uninstall(addons); err == nil {
		t.Error("uninstalled twice")
	}
	// restore with nothing installed
	if err := restoreBackup(addons); err != nil || !hasAddon(addons) || backupVersion(addons) != "" {
		t.Fatalf("restore into empty: %v", err)
	}
	install(addons, mkzip(t, good("0.9.29")), "0.9.29")
	if err := deleteBackup(addons); err != nil || backupVersion(addons) != "" {
		t.Fatalf("delete backup: %v", err)
	}
	if !hasAddon(addons) {
		t.Error("delete backup removed the install")
	}
	if b, _ := os.ReadFile(filepath.Join(addons, "OtherAddon", "x.lua")); string(b) != "keep" {
		t.Error("another addon was touched")
	}
	if err := deleteBackup(filepath.Dir(addons)); err == nil {
		t.Error("deleteBackup accepted a non-AddOns folder")
	}
}

func TestBrowse(t *testing.T) {
	addons := setup(t)
	iface := filepath.Dir(addons)
	l := browse(iface)
	if l.Usable != addons || len(l.Dirs) != 1 || !l.Dirs[0].IsAddOns {
		t.Fatalf("%+v", l)
	}
	if browse(filepath.Join(iface, "nope")).Error == "" {
		t.Error("no error for a missing folder")
	}
}

// Windows can keep a deleted folder in place for a while (something has it
// open); the update must still go through.
func TestLingeringBackupDoesNotBlockUpdate(t *testing.T) {
	addons := setup(t)
	iface := filepath.Dir(addons)
	install(addons, mkzip(t, good("0.9.28")), "0.9.28")
	install(addons, mkzip(t, good("0.9.29")), "0.9.29") // now there's a backup (0.9.28)

	oldRemove, oldSettle, oldTries := removeAll, settle, tries
	defer func() { removeAll, settle, tries = oldRemove, oldSettle, oldTries }()
	settle, tries = time.Millisecond, 3
	removeAll = func(p string) error {
		if filepath.Base(p) == backupName {
			return nil // "deleted", but still there
		}
		return os.RemoveAll(p)
	}
	if err := install(addons, mkzip(t, good("0.9.30")), "0.9.30"); err != nil {
		t.Fatalf("update blocked by a lingering backup: %v", err)
	}
	if v := installedVersion(filepath.Join(addons, "BorderWatch")); v != "0.9.30" {
		t.Fatalf("installed %q", v)
	}
	if backupVersion(addons) != "0.9.29" {
		t.Fatalf("backup %q", backupVersion(addons))
	}
	trash, _ := filepath.Glob(filepath.Join(iface, trashPrefix+"*"))
	if len(trash) != 1 {
		t.Fatalf("expected the old backup moved aside, got %v", trash)
	}
	// next run clears the leftover
	removeAll = forceRemoveAll
	install(addons, mkzip(t, good("0.9.31")), "0.9.31")
	if trash, _ := filepath.Glob(filepath.Join(iface, trashPrefix+"*")); len(trash) != 0 {
		t.Errorf("leftover not cleared: %v", trash)
	}
	if err := removeOurs(filepath.Join(iface, trashPrefix+"x", "..", "AddOns"), iface); err == nil {
		t.Error("removeOurs accepted a path that isn't ours")
	}
}

func TestRemovesReadOnlyFiles(t *testing.T) {
	addons := setup(t)
	install(addons, mkzip(t, good("0.9.28")), "0.9.28")
	install(addons, mkzip(t, good("0.9.29")), "0.9.29")
	b := backupPath(addons)
	os.Chmod(filepath.Join(b, "Core.lua"), 0o444)
	if err := deleteBackup(addons); err != nil || backupVersion(addons) != "" {
		t.Fatalf("read-only backup not deleted: %v", err)
	}
}
