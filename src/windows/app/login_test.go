//go:build windows

package main

import (
	"syscall"
	"testing"
	"unsafe"
)

// TestLoginItem runs on keys of its own, never on the user's startup apps.
func TestLoginItem(t *testing.T) {
	const root = `Software\AiberTyperTest`
	item := loginItem{run: root + `\Run`, approved: root + `\Approved`, name: "Test", command: `"C:\Con espacio\AiberTyper.exe" --login`}
	t.Cleanup(func() {
		advapi32.NewProc("RegDeleteTreeW").Call(syscall.HKEY_CURRENT_USER, uintptr(unsafe.Pointer(wstr(root))))
	})
	set := func(on bool) {
		t.Helper()
		if err := item.set(on); err != nil {
			t.Fatal(err)
		}
	}
	// approve writes what Task Manager does: 2 allowed, 3 switched off.
	approve := func(state byte) {
		data := make([]byte, 12)
		data[0] = state
		pRegSetKeyValueW.Call(syscall.HKEY_CURRENT_USER, uintptr(unsafe.Pointer(wstr(item.approved))), uintptr(unsafe.Pointer(wstr(item.name))),
			syscall.REG_BINARY, uintptr(unsafe.Pointer(&data[0])), uintptr(len(data)))
	}
	if item.on() {
		t.Fatal("on before it was ever set")
	}
	set(false) // nothing to remove is not an error
	set(true)
	if !item.on() {
		t.Fatal("off after turning it on")
	}
	approve(2)
	if !item.on() {
		t.Error("off while Task Manager allows it")
	}
	approve(3)
	if item.on() {
		t.Error("on while Task Manager has it switched off")
	}
	set(true)
	if !item.on() {
		t.Error("turning it on again leaves Task Manager's switch off")
	}
	moved := item
	moved.command = `"D:\AiberTyper.exe" --login`
	if moved.on() {
		t.Error("a copy at another path reads as on")
	}
	set(false)
	if item.on() {
		t.Error("on after turning it off")
	}
}
