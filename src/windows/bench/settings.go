//go:build windows

package main

import (
	"fmt"
	"path/filepath"
	"strings"
	"time"
)

// settingsSteps checks the settings window with the real mouse and keyboard, saves a screenshot of each tab and
// measures it: the CPU while it is open and still, and the memory while open and once closed again.
func settingsSteps(a *app, shots string, check func(bool, string), measure func(string, float64, func())) (open, closed float64) {
	state := func() string { return a.send("settings-state") }
	expect := func(what string, wants ...string) {
		s := state()
		for _, want := range wants {
			check(strings.Contains(s+" ", want+" "), what+": want "+want+" in "+s)
		}
	}
	a.send("settings ajustes")
	time.Sleep(500 * time.Millisecond)
	expect("the settings window opens in front", "visible=true", "foreground=true", "tab=Ajustes")

	// The language switch goes there and back, so the later steps find the same session.
	for _, lang := range []struct{ label, id string }{{"English", "en"}, {"Español", "es"}} {
		if strings.Contains(a.send("state"), "lang="+lang.id) {
			continue
		}
		check(a.clickOn("lang-"+lang.label), "the "+lang.label+" switch is clickable")
		s := a.send("state")
		check(strings.Contains(s, "lang="+lang.id), "clicking "+lang.label+" switches the language: "+s)
	}

	press(0x11, 0x09) // Ctrl+Tab
	expect("Ctrl+Tab goes to the next tab", "tab=Colecciones")
	press(0x09) // Tab
	expect("Tab focuses the first control of the page", "focus=import")
	check(a.clickOn("tab2"), "the Historial tab is clickable")
	expect("a click changes the tab", "tab=Historial", "scroll=0")
	wheel(-1)
	check(!strings.Contains(state(), "scroll=0 "), "the wheel scrolls Historial: "+state())
	press(0x24) // Home
	expect("Home scrolls back up", "scroll=0")
	check(a.clickOn("day150"), "the days of the calendar are clickable")
	expect("a click pins a day", "day=150")
	a.send("settings análisis")
	time.Sleep(200 * time.Millisecond)
	check(a.clickOn("tip-next"), "the arrow of the tips is clickable")
	expect("the arrow shows the next tip", "tip=1")

	for i, tab := range []string{"ajustes", "colecciones", "historial", "análisis"} {
		a.send("settings " + tab)
		name := []string{"settings", "settings-collections", "settings-history", "settings-analysis"}[i]
		a.send("settings-shot " + filepath.Join(shots, name+".png"))
		a.send("settings-shot " + filepath.Join(shots, name+"@2x.png") + " 2")
	}
	// Leaves the tips in the middle of a card's turn (clickOn would wait for its end): its timer must stop all the same.
	var x, y int
	fmt.Sscanf(a.send("where tip-next"), "at %d %d", &x, &y)
	pSetCursorPos.Call(uintptr(x), uintptr(y))
	time.Sleep(200 * time.Millisecond)
	mouseButton(2)
	mouseButton(4)
	time.Sleep(100 * time.Millisecond)
	a.send("settings historial")
	time.Sleep(time.Second)
	a.stats() // leaves the frames of the steps above out of the next phase
	measure("Settings open on Historial, idle", idleCPUBudget, func() { time.Sleep(5 * time.Second) })
	a.stats()
	time.Sleep(time.Second)
	frames := a.stat("render_n")
	check(frames == 0, fmt.Sprintf("the settings window draws nothing while still: %.0f frames in a second", frames))
	measure("Settings, pointer over the calendar", typingCPUBudget, func() {
		var x, y int
		fmt.Sscanf(a.send("where day14"), "at %d %d", &x, &y)
		for i := range 150 {
			pSetCursorPos.Call(uintptr(x+i*3), uintptr(y))
			time.Sleep(30 * time.Millisecond)
		}
	})
	open = a.stat("private_kb") / 1024
	press(0x1B) // Esc
	expect("Esc closes the window", "visible=false")
	return open, a.stat("private_kb") / 1024
}

// wheel turns the mouse wheel by notches, up when positive.
func wheel(notches int) {
	in := mouseInput{Data: uint32(int32(notches * 120)), Flags: 0x800} // MOUSEEVENTF_WHEEL
	sendMouse(in)
	time.Sleep(300 * time.Millisecond)
}
