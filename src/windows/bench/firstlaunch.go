//go:build windows

package main

import (
	"os"
	"path/filepath"
	"strings"
	"time"
)

// checkFirstLaunch runs the app as a fresh install: the panel opens by itself with the welcome line and the keyboard,
// and closing it saves that the welcome was shown.
func checkFirstLaunch(exe, shots string, check func(ok bool, what string)) {
	a, cmd, in, dir := launch(exe, "--bench", "first-launch")
	time.Sleep(time.Second)
	state := a.send("state")
	check(strings.Contains(state, "visible=true welcome=true") && strings.Contains(state, "foreground=true"),
		"the first launch opens the panel with the welcome: "+state)
	a.send("shot " + filepath.Join(shots, "welcome.png"))
	a.send("scale 2")
	a.send("shot " + filepath.Join(shots, "welcome@2x.png"))
	a.send("scale 0")
	press(0x1B) // Esc hides
	state = a.send("state")
	check(strings.Contains(state, "visible=false welcome=false"), "Esc ends the welcome: "+state)
	settings, _ := os.ReadFile(filepath.Join(dir, "settings.json"))
	check(strings.Contains(string(settings), `"welcomed": true`), "the ended welcome is saved: "+string(settings))
	in.Close()
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	select {
	case <-done:
	case <-time.After(10 * time.Second):
		cmd.Process.Kill()
		check(false, "the first-launch run did not quit at end of input")
	}
}
