//go:build windows

package main

import (
	"os"
	"strings"
	"syscall"
	"unsafe"
)

// The start-at-sign-in option, the counterpart of LoginItem in SettingsView.swift: a value under the current user's Run
// key, so it needs no administrator rights. Nothing is copied to settings.json: Windows is asked every time, because the
// user can also switch it off in Task Manager or in Settings, Startup apps.

const (
	runKey = `Software\Microsoft\Windows\CurrentVersion\Run`
	// approvedKey holds what the user chose in Task Manager or Settings for each Run value; none means allowed.
	approvedKey = `Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run`
	loginValue  = "AiberTyper"
	// loginFlag marks a start at sign-in, which stays in the tray: no panel and no notification.
	loginFlag = "--login"
)

var (
	advapi32            = syscall.NewLazyDLL("advapi32.dll")
	pRegGetValueW       = advapi32.NewProc("RegGetValueW")
	pRegSetKeyValueW    = advapi32.NewProc("RegSetKeyValueW")
	pRegDeleteKeyValueW = advapi32.NewProc("RegDeleteKeyValueW")
)

// loginItem is where the option lives; the tests use keys of their own.
type loginItem struct{ run, approved, name, command string }

func appLoginItem() loginItem {
	exe, _ := os.Executable()
	return loginItem{run: runKey, approved: approvedKey, name: loginValue, command: `"` + exe + `" ` + loginFlag}
}

// on: Windows starts this very exe at sign-in. A value left by a copy at another path reads as off, and turning it on
// points it here.
func (l loginItem) on() bool {
	command := make([]uint16, 1024)
	if n, ok := regRead(l.run, l.name, 0x2, unsafe.Pointer(&command[0]), len(command)*2); !ok || n == 0 { // RRF_RT_REG_SZ
		return false
	}
	if !strings.EqualFold(syscall.UTF16ToString(command), l.command) {
		return false
	}
	state := make([]byte, 64)
	n, ok := regRead(l.approved, l.name, 0x8, unsafe.Pointer(&state[0]), len(state)) // RRF_RT_REG_BINARY
	return !ok || n == 0 || state[0]&1 == 0                                          // odd: switched off by the user
}

// set turns the option on or off. Turning it on also clears a "disabled" left by Task Manager, or it would do nothing.
func (l loginItem) set(on bool) error {
	if on {
		command := syscall.StringToUTF16(l.command)
		r, _, _ := pRegSetKeyValueW.Call(syscall.HKEY_CURRENT_USER, uintptr(unsafe.Pointer(wstr(l.run))), uintptr(unsafe.Pointer(wstr(l.name))),
			syscall.REG_SZ, uintptr(unsafe.Pointer(&command[0])), uintptr(len(command)*2))
		if r != 0 {
			return syscall.Errno(r)
		}
	} else if err := regDelete(l.run, l.name); err != nil {
		return err
	}
	return regDelete(l.approved, l.name)
}

func regRead(key, name string, kind uintptr, data unsafe.Pointer, size int) (int, bool) {
	n := uint32(size)
	r, _, _ := pRegGetValueW.Call(syscall.HKEY_CURRENT_USER, uintptr(unsafe.Pointer(wstr(key))), uintptr(unsafe.Pointer(wstr(name))),
		kind, 0, uintptr(data), uintptr(unsafe.Pointer(&n)))
	return int(n), r == 0
}

// regDelete removes a value; one that is not there is fine.
func regDelete(key, name string) error {
	r, _, _ := pRegDeleteKeyValueW.Call(syscall.HKEY_CURRENT_USER, uintptr(unsafe.Pointer(wstr(key))), uintptr(unsafe.Pointer(wstr(name))))
	if err := syscall.Errno(r); r != 0 && err != syscall.ERROR_FILE_NOT_FOUND {
		return err
	}
	return nil
}

// loginItemOn is the option's real state in Windows.
func loginItemOn() bool { return appLoginItem().on() }

func (a *app) toggleLoginItem() {
	if a.inDialog { // as in importCollections
		return
	}
	item := appLoginItem()
	wanted := !item.on()
	if err := item.set(wanted); err != nil {
		title := "No se pudo desactivar «Abrir al iniciar sesión»"
		if wanted {
			title = "No se pudo activar «Abrir al iniciar sesión»"
		}
		defer a.beginDialogs()()
		alert(a.dialogOwner, title, err.Error())
	}
}
