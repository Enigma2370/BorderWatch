//go:build windows

package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

var (
	user32     = syscall.NewLazyDLL("user32.dll")
	shell32    = syscall.NewLazyDLL("shell32.dll")
	messageBox = user32.NewProc("MessageBoxW")
	shellExec  = shell32.NewProc("ShellExecuteW")
)

func alert(text string) {
	t, _ := syscall.UTF16PtrFromString(text)
	c, _ := syscall.UTF16PtrFromString("Border Watch Updater")
	messageBox.Call(0, uintptr(unsafe.Pointer(t)), uintptr(unsafe.Pointer(c)), 0x40) // MB_ICONINFORMATION
}

// Open a folder in Explorer or a link in the default browser.
func openPath(p string) {
	verb, _ := syscall.UTF16PtrFromString("open")
	file, _ := syscall.UTF16PtrFromString(p)
	shellExec.Call(0, uintptr(unsafe.Pointer(verb)), uintptr(unsafe.Pointer(file)), 0, 0, 1)
}

// An app-style window (no tabs or address bar) from Edge, or Chrome.
func appBrowser() string {
	var list []string
	for _, env := range []string{"ProgramFiles(x86)", "ProgramFiles", "LocalAppData"} {
		if d := os.Getenv(env); d != "" {
			list = append(list,
				filepath.Join(d, "Microsoft", "Edge", "Application", "msedge.exe"),
				filepath.Join(d, "Google", "Chrome", "Application", "chrome.exe"))
		}
	}
	for _, p := range list {
		if st, err := os.Stat(p); err == nil && !st.IsDir() {
			return p
		}
	}
	return ""
}

func main() {
	a := newApp()
	url, err := a.start()
	if err != nil {
		alert("Couldn't start: " + err.Error())
		return
	}
	if b := appBrowser(); b != "" {
		// Its own small profile, so this window is its own process and the
		// updater can close when it does.
		profile := filepath.Join(os.Getenv("LocalAppData"), "BorderWatchUpdater", "window")
		cmd := exec.Command(b, "--app="+url, "--user-data-dir="+profile, "--window-size=1040,780",
			"--no-first-run", "--no-default-browser-check", "--disable-features=Translate")
		if err := cmd.Start(); err == nil {
			started := time.Now()
			go func() {
				cmd.Wait()
				// A quick exit means an already-open window took the page
				// over; then wait for it to go idle instead.
				if time.Since(started) > 5*time.Second {
					a.stop()
				}
			}()
			<-a.quit
			return
		}
	}
	// No Edge or Chrome: the default browser (closes after 10 idle minutes).
	openPath(url)
	<-a.quit
}

var (
	kernel32         = syscall.NewLazyDLL("kernel32.dll")
	queryProcessName = kernel32.NewProc("QueryFullProcessImageNameW")
)

// Is the game running from this AddOns folder's install? WoW keeps addon
// files open while it runs, so Windows won't let them be moved or replaced.
// Matches any process started from the game folder (…\_forever_\); if its
// path can't be read (e.g. the game runs as admin), a Wow*.exe by name.
func gameRunning(addons string) bool {
	if addons == "" {
		return false
	}
	game := strings.ToLower(filepath.Dir(filepath.Dir(addons))) + `\`
	snap, err := syscall.CreateToolhelp32Snapshot(syscall.TH32CS_SNAPPROCESS, 0)
	if err != nil {
		return false
	}
	defer syscall.CloseHandle(snap)
	var e syscall.ProcessEntry32
	e.Size = uint32(unsafe.Sizeof(e))
	for err = syscall.Process32First(snap, &e); err == nil; err = syscall.Process32Next(snap, &e) {
		name := strings.ToLower(syscall.UTF16ToString(e.ExeFile[:]))
		if !strings.HasSuffix(name, ".exe") || e.ProcessID == 0 {
			continue
		}
		if p := processPath(e.ProcessID); p != "" {
			if strings.HasPrefix(strings.ToLower(p), game) {
				return true
			}
		} else if strings.HasPrefix(name, "wow") {
			return true
		}
	}
	return false
}

func processPath(pid uint32) string {
	const queryLimited = 0x1000 // PROCESS_QUERY_LIMITED_INFORMATION
	h, err := syscall.OpenProcess(queryLimited, false, pid)
	if err != nil {
		return ""
	}
	defer syscall.CloseHandle(h)
	buf := make([]uint16, 1024)
	n := uint32(len(buf))
	r, _, _ := queryProcessName.Call(uintptr(h), 0, uintptr(unsafe.Pointer(&buf[0])), uintptr(unsafe.Pointer(&n)))
	if r == 0 {
		return ""
	}
	return syscall.UTF16ToString(buf[:n])
}
