//go:build windows

package main

import (
	"fmt"
	"strings"
	"syscall"
	"time"
	"unicode/utf16"
	"unsafe"

	"aibertyper/typer"
)

// settingsWindow is the settings window (tray menu, Ajustes…): the counterpart of SettingsView.swift. A normal Windows
// window with its own title bar, so it moves, minimizes and shows in the taskbar like any other. The tabs are drawn by
// hand with the panel's controls. Everything it needs exists only while it is open: closing it frees the window and its
// bitmap, and with it closed the app has no timer or memory of it.
type settingsWindow struct {
	app        *app
	hwnd       uintptr // 0 while closed
	registered bool

	// Frame: a DIB the size of the client area, copied to the screen in WM_PAINT.
	dc, dib uintptr
	bits    unsafe.Pointer
	w, h    int // pixels
	frame   *canvas
	scale   float32

	page      int
	scroll    float32 // DIPs of the page above the visible part
	maxScroll float32
	hits      []hit // the tabs, then the page's, in the order Tab visits them
	tabHits   int
	hover     string
	pressed   string
	focus     string // id of the control with the keyboard focus
	showFocus bool   // the ring shows once the keyboard is used, as in Windows' own dialogs
	tracking  bool
	dragY     float32 // where the scroll thumb was grabbed
	high      uint16  // first half of a surrogate pair

	history  historyPage
	analysis analysisPage

	animateUntil time.Time // when the frame timer stops
}

// settingsPage is one tab. draw lays the page out from (x, y), w wide, and returns the height it used; the window
// scrolls what does not fit. The rest is optional: key returns true for the keys it uses, char gets composed
// characters, and shown runs when the tab appears and when the window becomes active again.
type settingsPage struct {
	title string
	icon  func(c *canvas, x, y float32, col color)
	draw  func(v *view, x, y, w float32) float32
	key   func(vk int) bool
	char  func(r rune)
	shown func()
}

func (a *app) settingsPages() []settingsPage {
	w := a.settingsWin
	return []settingsPage{
		{title: "Ajustes", icon: iconKeyboard, draw: w.drawGeneral},
		{title: "Colecciones", icon: iconBooks, draw: w.drawCollections},
		{title: "Historial", icon: iconChart, draw: w.drawHistory, shown: w.history.reset},
		{title: "Análisis", icon: iconBulb, draw: w.drawAnalysis},
		{title: rankingTitle, icon: iconTrophy, draw: a.ranking.draw, key: a.ranking.key, char: a.ranking.char, shown: a.ranking.open},
	}
}

const (
	settingsWidth     = 640
	settingsHeight    = 600
	settingsMinHeight = 320
	settingsPad       = 28
	settingsHeader    = 78
	settingsStyle     = wsOverlapped | wsCaption | wsSysMenu | wsThickFrame | wsMinimizeBox
	tipTimer          = 1
)

// showSettings opens the settings window, or brings it to the front.
func (a *app) showSettings() {
	w := a.settingsWin
	if a.panel.visible() {
		a.hide(false)
	}
	a.session.ReloadCollections() // files imported or edited in the folder show up
	if w.hwnd == 0 {
		w.open()
	} else if r, _, _ := pIsIconic.Call(w.hwnd); r != 0 {
		pShowWindow.Call(w.hwnd, swRestore)
	}
	focus(w.hwnd)
	w.invalidate()
}

func (w *settingsWindow) open() {
	class := wstr("AiberTyperSettings")
	instance, _, _ := pGetModuleHandleW.Call(0)
	if !w.registered {
		// Once per process: Go never frees a callback.
		cursor, _, _ := pLoadCursorW.Call(0, idcArrow)
		icon, _, _ := pLoadImageW.Call(instance, 1, 1, 0, 0, 0x40|0x8000) // the exe's icon; default size, shared
		wc := wndClassEx{WndProc: syscall.NewCallback(w.wndProc), Instance: instance, Icon: icon, Cursor: cursor, ClassName: class}
		wc.Size = uint32(unsafe.Sizeof(wc))
		pRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))
		w.registered = true
	}
	// On the monitor under the mouse, created small there first so Windows gives it that monitor's scale.
	work := workAreaAtCursor()
	hwnd, _, _ := pCreateWindowExW.Call(0, uintptr(unsafe.Pointer(class)), uintptr(unsafe.Pointer(wstr("Ajustes de Aiber Typer"))),
		settingsStyle, uintptr(work.Left), uintptr(work.Top), 100, 100, 0, 0, instance, 0)
	w.hwnd = hwnd
	// Dark title bar in the window's own color. Windows 10 knows only the first attribute and ignores the others.
	for attribute, value := range map[uintptr]uint32{20: 1, 35: colorRef(gBg), 36: colorRef(gFg), 34: colorRef(border())} {
		pDwmSetWindowAttribute.Call(hwnd, attribute, uintptr(unsafe.Pointer(&value)), 4)
	}
	w.scale = w.dpiScale()
	r := rect{Right: int32(settingsWidth * w.scale), Bottom: int32(settingsHeight * w.scale)}
	w.outer(&r)
	width, height := r.Right-r.Left, min(r.Bottom-r.Top, work.Bottom-work.Top)
	x, y := work.Left+(work.Right-work.Left-width)/2, work.Top+(work.Bottom-work.Top-height)*2/5
	pSetWindowPos.Call(hwnd, 0, uintptr(x), uintptr(y), uintptr(width), uintptr(height), swpNoZOrder|swpNoActivate)
	w.shown()
	pShowWindow.Call(hwnd, swShow)
}

func workAreaAtCursor() rect {
	var pt point
	pGetCursorPos.Call(uintptr(unsafe.Pointer(&pt)))
	mon, _, _ := pMonitorFromPoint.Call(uintptr(*(*uint64)(unsafe.Pointer(&pt))), 2) // nearest
	mi := monitorInfo{}
	mi.Size = uint32(unsafe.Sizeof(mi))
	pGetMonitorInfoW.Call(mon, uintptr(unsafe.Pointer(&mi)))
	return mi.Work
}

// colorRef is col as Win32's 0x00BBGGRR.
func colorRef(col color) uint32 {
	c := uint32(col)
	return c&0xFF<<16 | c&0xFF00 | c>>16&0xFF
}

// outer grows a client rectangle to the window around it.
func (w *settingsWindow) outer(r *rect) {
	pAdjustWindowRectExForDpi.Call(uintptr(unsafe.Pointer(r)), settingsStyle, 0, 0, uintptr(w.scale*96+0.5))
}

func (w *settingsWindow) dpiScale() float32 {
	dpi, _, _ := pGetDpiForWindow.Call(w.hwnd)
	if dpi == 0 {
		dpi = 96
	}
	return float32(dpi) / 96
}

func (w *settingsWindow) close() {
	if w.hwnd != 0 {
		pDestroyWindow.Call(w.hwnd)
	}
}

// release frees the frame once the window is gone.
func (w *settingsWindow) release() {
	if w.frame != nil {
		w.frame.close()
		pDeleteDC.Call(w.dc) // before the bitmap, which it holds selected
		pDeleteObject.Call(w.dib)
	}
	*w = settingsWindow{app: w.app, registered: w.registered, page: w.page, history: newHistoryPage()}
}

// active: the window is open and has the keyboard.
func (w *settingsWindow) active() bool {
	fg, _, _ := pGetForegroundWindow.Call()
	return w.hwnd != 0 && fg == w.hwnd
}

// invalidate asks for one redraw; nothing happens while the window is closed.
func (w *settingsWindow) invalidate() {
	if w.hwnd != 0 {
		pInvalidateRect.Call(w.hwnd, 0, 0)
	}
}

// do runs a session change from a click and redraws.
func (w *settingsWindow) do(change func()) func() {
	return func() {
		change()
		w.invalidate()
	}
}

func (w *settingsWindow) shown() {
	if shown := w.app.settingsPages()[w.page].shown; shown != nil {
		shown()
	}
}

func (w *settingsWindow) setPage(page int) {
	n := len(w.app.settingsPages())
	page = (page + n) % n
	if page != w.page {
		w.page, w.scroll, w.hover, w.focus = page, 0, "", ""
		w.shown()
	}
	w.invalidate()
}

// paint draws a frame into the DIB and copies it to the window.
func (w *settingsWindow) paint() {
	var ps paintStruct
	dc, _, _ := pBeginPaint.Call(w.hwnd, uintptr(unsafe.Pointer(&ps)))
	defer pEndPaint.Call(w.hwnd, uintptr(unsafe.Pointer(&ps)))
	start := now()
	var r rect
	pGetClientRect.Call(w.hwnd, uintptr(unsafe.Pointer(&r)))
	if r.Right <= 0 || r.Bottom <= 0 {
		return
	}
	if int(r.Right) != w.w || int(r.Bottom) != w.h || w.frame == nil || w.frame.scale != w.scale {
		w.resize(dc, int(r.Right), int(r.Bottom))
	}
	w.draw(w.frame, float32(w.w)/w.scale, float32(w.h)/w.scale)
	gdip("GdipFlush", w.frame.g, 1)
	pBitBlt.Call(dc, 0, 0, uintptr(w.w), uintptr(w.h), w.dc, 0, 0, srcCopy)
	w.app.panel.rendered(now().Sub(start))
}

func (w *settingsWindow) resize(screen uintptr, width, height int) {
	if w.frame != nil {
		w.frame.close()
	} else {
		w.dc, _, _ = pCreateCompatibleDC.Call(screen)
	}
	old := w.dib
	w.dib, w.bits = dibSection(w.dc, width, height)
	pSelectObject.Call(w.dc, w.dib)
	if old != 0 {
		pDeleteObject.Call(old)
	}
	w.w, w.h = width, height
	w.frame = newCanvas(newBitmap(width, height, pixelFormat32bppPARGB, w.bits), w.scale)
}

// draw draws the window's content, width × height DIPs, and records what can be clicked.
func (w *settingsWindow) draw(c *canvas, width, height float32) {
	page := w.app.settingsPages()[w.page]
	var v *view
	for {
		c.fillRect(0, 0, width, height, gBg)
		v = w.view(c, settingsHeader-w.scroll)
		used := page.draw(v, settingsPad, 0, settingsWidth-2*settingsPad) + 24
		w.maxScroll = max(0, settingsHeader+used-height)
		if w.scroll <= w.maxScroll {
			break
		}
		w.scroll = w.maxScroll // the page got shorter or the window taller
	}
	w.drawFocus(c, v.hits)
	// Last, so it covers what scrolls under it.
	header := w.view(c, 0)
	w.drawHeader(header, width)
	w.drawFocus(c, header.hits)
	w.tabHits = len(header.hits)
	w.hits = append(header.hits, v.hits...)
	w.drawScrollbar(c, width, height)
}

func (w *settingsWindow) view(c *canvas, oy float32) *view {
	return &view{c: c, app: w.app, s: w.app.session, oy: oy, hover: w.hover, pressed: w.pressed}
}

func (w *settingsWindow) drawFocus(c *canvas, hits []hit) {
	for _, h := range hits {
		if w.showFocus && h.id == w.focus {
			c.strokeRound(h.x-4, h.y-3, h.w+8, h.h+6, 8, 1.5, gFg)
			return
		}
	}
}

// drawHeader draws the tabs over the pink glow, which starts at nothing under the title bar so no seam shows.
func (w *settingsWindow) drawHeader(v *view, width float32) {
	c := v.c
	c.fillRect(0, 0, width, settingsHeader, gBg)
	glow := radial(-420, 0, 840, 2*settingsHeader, gPink.times(0.22))
	gdip("GdipFillRectangle", c.g, glow, f32(0), f32(0), f32(width), f32(settingsHeader))
	deleteBrush(glow)
	c.fillRect(0, settingsHeader-1, width, 1, border())

	const tabW, tabH, gap = 92, 58, 6
	pages := w.app.settingsPages()
	x := (width - float32(len(pages))*(tabW+gap) + gap) / 2
	for i, page := range pages {
		const y = 8
		hovered := v.button(fmt.Sprint("tab", i), x, y, tabW, tabH, func() { w.setPage(i) })
		f, fg := ui(12, regular), opaque|0xD9CCD0
		switch {
		case i == w.page:
			f, fg = ui(12, bold), gPink
			v.fillRound(x, y, tabW, tabH, 8, gPink.times(0.18))
		case hovered:
			v.fillRound(x, y, tabW, tabH, 8, gPink.times(0.15))
		}
		page.icon(c, x+tabW/2-10, y+8, fg)
		v.text(page.title, f, x+(tabW-v.width(page.title, f))/2, y+34, fg)
		x += tabW + gap
	}
}

// thumb is the scroll bar's handle: its top and height, in DIPs.
func (w *settingsWindow) thumb(height float32) (y, h float32) {
	track := height - settingsHeader - 8
	h = max(32, track*(height-settingsHeader)/(height-settingsHeader+w.maxScroll))
	return settingsHeader + 4 + (track-h)*w.scroll/w.maxScroll, h
}

func (w *settingsWindow) drawScrollbar(c *canvas, width, height float32) {
	if w.maxScroll <= 0 {
		return
	}
	y, h := w.thumb(height)
	thick, col := float32(4), muted().times(0.45)
	if w.hover == "scroll" || w.pressed == "scroll" {
		thick, col = 6, muted()
	}
	c.fillRound(width-5-thick, y, thick, h, thick/2, col)
	w.hits = append(w.hits, hit{x: width - 16, y: y, w: 16, h: h, id: "scroll", pointerOnly: true})
}

func (w *settingsWindow) hitAt(x, y float32) (hit, bool) {
	for i := len(w.hits) - 1; i >= 0; i-- {
		if i >= w.tabHits && y < settingsHeader {
			continue // scrolled under the tabs
		}
		h := w.hits[i]
		if x >= h.x && x < h.x+h.w && y >= h.y && y < h.y+h.h {
			return h, true
		}
	}
	return hit{}, false
}

func (w *settingsWindow) scrollTo(y float32) {
	if y = min(max(y, 0), w.maxScroll); y != w.scroll {
		w.scroll = y
		w.invalidate()
	}
}

// moveFocus gives the focus to the next control (step 1) or the one before (-1), and scrolls it into view.
func (w *settingsWindow) moveFocus(step int) {
	var ids []hit
	at := -1
	for _, h := range w.hits {
		if h.pointerOnly {
			continue
		}
		if h.id == w.focus {
			at = len(ids)
		}
		ids = append(ids, h)
	}
	if len(ids) == 0 {
		return
	}
	switch {
	case at < 0 && step > 0:
		at = min(w.tabHits, len(ids)-1) // the first control of the page
	case at < 0:
		at = len(ids) - 1
	default:
		at = (at + step + len(ids)) % len(ids)
	}
	h := ids[at]
	w.focus, w.showFocus = h.id, true
	if at >= w.tabHits {
		bottom := float32(w.h) / w.scale
		if h.y < settingsHeader+12 {
			w.scrollTo(w.scroll + h.y - settingsHeader - 12)
		} else if h.y+h.h > bottom-12 {
			w.scrollTo(w.scroll + h.y + h.h - bottom + 12)
		}
	}
	w.invalidate()
}

// key handles vk; false lets it through to WM_CHAR.
func (w *settingsWindow) key(vk int) bool {
	page := w.app.settingsPages()[w.page]
	if page.key != nil && page.key(vk) {
		w.invalidate()
		return true
	}
	ctrl, shift := keyDown(typer.VKControl), keyDown(typer.VKShift)
	step := 1
	if shift {
		step = -1
	}
	visible := float32(w.h)/w.scale - settingsHeader
	switch {
	case ctrl && vk == typer.VKTab:
		w.setPage(w.page + step)
	case vk == typer.VKTab:
		w.moveFocus(step)
	case vk == typer.VKEscape:
		w.close()
	case vk == typer.VKReturn || vk == typer.VKSpace:
		for _, h := range w.hits {
			if h.id == w.focus && h.action != nil {
				w.showFocus = true
				h.action()
				w.invalidate()
				break
			}
		}
	case (vk == typer.VKLeft || vk == typer.VKRight) && strings.HasPrefix(w.focus, "tab"):
		next := w.page + 1
		if vk == typer.VKLeft {
			next = w.page - 1
		}
		w.setPage(next)
		w.focus, w.showFocus = fmt.Sprint("tab", w.page), true
	case vk == typer.VKUp:
		w.scrollTo(w.scroll - 48)
	case vk == typer.VKDown:
		w.scrollTo(w.scroll + 48)
	case vk == typer.VKPrior:
		w.scrollTo(w.scroll - visible*0.9)
	case vk == typer.VKNext:
		w.scrollTo(w.scroll + visible*0.9)
	case vk == typer.VKHome:
		w.scrollTo(0)
	case vk == typer.VKEnd:
		w.scrollTo(w.maxScroll)
	default:
		return false
	}
	return true
}

func (w *settingsWindow) setHover(id string) {
	if w.hover != id {
		w.hover = id
		w.invalidate()
	}
}

func (w *settingsWindow) wndProc(hwnd, m, wparam, lparam uintptr) uintptr {
	x, y := float32(loword(lparam))/max(w.scale, 1), float32(hiword(lparam))/max(w.scale, 1) // for the mouse messages
	switch m {
	case wmPaint:
		w.paint()
		return 0
	case wmEraseBkgnd:
		return 1 // paint covers it all; erasing first would flicker
	case wmSize:
		w.invalidate()
		return 0
	case wmGetMinMaxInfo:
		if w.scale > 0 {
			// Only the height changes: the pages are laid out for one width.
			r := rect{Right: int32(settingsWidth * w.scale), Bottom: int32(settingsMinHeight * w.scale)}
			w.outer(&r)
			info := (*minMaxInfo)(unsafe.Pointer(lparam))
			info.MinTrackSize = point{r.Right - r.Left, r.Bottom - r.Top}
			info.MaxTrackSize.X = r.Right - r.Left
		}
		return 0
	case wmDpiChanged:
		w.scale = float32(loword(wparam)) / 96
		r := (*rect)(unsafe.Pointer(lparam))
		pSetWindowPos.Call(hwnd, 0, uintptr(r.Left), uintptr(r.Top), uintptr(r.Right-r.Left), uintptr(r.Bottom-r.Top), swpNoZOrder|swpNoActivate)
		w.invalidate()
		return 0
	case wmTimer:
		// Stopped here and not by the drawing: another tab or a minimized window does not draw the cards.
		if !now().Before(w.animateUntil) {
			pKillTimer.Call(w.hwnd, tipTimer)
		}
		w.invalidate()
		return 0
	case wmSetCursor:
		if loword(lparam) == htClient {
			cursor := uintptr(idcArrow)
			if w.hover != "" && w.hover != "scroll" {
				cursor = idcHand
			}
			c, _, _ := pLoadCursorW.Call(0, cursor)
			pSetCursor.Call(c)
			return 1
		}
	case wmMouseMove:
		if w.pressed == "scroll" {
			height := float32(w.h) / w.scale
			_, h := w.thumb(height)
			if room := height - settingsHeader - 8 - h; room > 0 {
				w.scrollTo((y - w.dragY - settingsHeader - 4) / room * w.maxScroll)
			}
			return 0
		}
		if !w.tracking {
			tme := trackMouseEvent{Flags: tmeLeave, Track: hwnd}
			tme.Size = uint32(unsafe.Sizeof(tme))
			pTrackMouseEvent.Call(uintptr(unsafe.Pointer(&tme)))
			w.tracking = true
		}
		h, _ := w.hitAt(x, y)
		w.setHover(h.id)
		return 0
	case wmMouseLeave:
		w.tracking = false
		w.setHover("")
		return 0
	case wmMouseWheel:
		w.scrollTo(w.scroll - float32(hiword(wparam))/120*72)
		w.hover = "" // what is under the pointer moved: the next move sets it
		return 0
	case wmLButtonDown:
		h, _ := w.hitAt(x, y)
		w.pressed, w.dragY = h.id, y-h.y
		w.showFocus = false
		if h.id == "scroll" {
			pSetCapture.Call(hwnd)
		} else if !h.pointerOnly {
			w.focus = h.id // empty on the background
		}
		w.invalidate()
		return 0
	case wmLButtonUp:
		h, ok := w.hitAt(x, y)
		pressed := w.pressed
		w.pressed = ""
		pReleaseCapture.Call()
		if ok && h.id == pressed && h.action != nil {
			w.hover = "" // a click can replace the control under the mouse
			h.action()
		}
		w.invalidate()
		return 0
	case wmCaptureChanged:
		w.pressed = ""
		w.invalidate()
		return 0
	case wmKeyDown:
		if w.key(int(wparam)) {
			return 0
		}
	case wmChar:
		w.char(uint16(wparam))
		return 0
	case wmActivate:
		if wparam&0xFFFF != waInactive && w.scale > 0 {
			w.shown() // a round may have ended meanwhile
			w.invalidate()
		}
	case wmDestroy:
		w.release()
		return 0
	}
	r, _, _ := pDefWindowProcW.Call(hwnd, m, wparam, lparam)
	return r
}

// char hands one composed character to the page.
func (w *settingsWindow) char(u uint16) {
	page := w.app.settingsPages()[w.page]
	r := rune(u)
	if utf16.IsSurrogate(r) && u < 0xDC00 {
		w.high = u
		return
	}
	if w.high != 0 {
		r, w.high = utf16.DecodeRune(rune(w.high), r), 0
	}
	if page.char != nil {
		page.char(r)
		w.invalidate()
	}
}

// animate runs the frame timer until the animation started at since is over.
func (w *settingsWindow) animate(since time.Time, length time.Duration) {
	if w.hwnd == 0 {
		return
	}
	if end := since.Add(length); now().Before(end) && end != w.animateUntil {
		w.animateUntil = end
		pSetTimer.Call(w.hwnd, tipTimer, 15, 0)
	}
}

// snapshot saves the current tab at scale, height DIPs tall (0: all of it), for the bench's screenshots.
func (w *settingsWindow) snapshot(path string, scale, height float32) error {
	saved := *w
	defer func() { *w = saved }()
	w.hover, w.scroll = "", 0
	if height == 0 {
		w.draw(measurer, settingsWidth, settingsHeight)
		height = settingsHeight + w.maxScroll
	}
	c := newCanvas(newBitmap(int(settingsWidth*scale), int(height*scale), pixelFormat32bppPARGB, nil), scale)
	defer c.close()
	w.draw(c, settingsWidth, height)
	return savePNG(c.bmp, path)
}
