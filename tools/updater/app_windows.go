//go:build windows

package main

import (
	"os"
	"os/exec"
	"path/filepath"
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
