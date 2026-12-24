//go:build !windows

package main

import (
	"fmt"
	"os/exec"
	"runtime"
)

// Not for players: lets the window be developed and tested on Linux/macOS.
func openPath(p string) {
	cmd := "xdg-open"
	if runtime.GOOS == "darwin" {
		cmd = "open"
	}
	exec.Command(cmd, p).Start()
}

func main() {
	a := newApp()
	url, err := a.start()
	if err != nil {
		fmt.Println(err)
		return
	}
	fmt.Println(url)
	<-a.quit
}

// Only checked on Windows.
func gameRunning(addons string) bool { return false }
