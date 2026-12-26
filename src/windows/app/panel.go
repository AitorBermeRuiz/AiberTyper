//go:build windows

package main

import (
	"runtime/debug"
	"syscall"
	"time"
	"unicode/utf16"
	"unsafe"

	"aibertyper/typer"
)

// panel is the floating window: a layered popup redrawn into a premultiplied bitmap on each change, with keyboard
// and mouse handling. The Windows counterpart of the NSPanel and the key monitor in main.swift.
type panel struct {
	app  *app
	hwnd uintptr

	// Frame: a DIB the size of the window, wrapped by a GDI+ canvas.
	dc, dib    uintptr
	bits       unsafe.Pointer
	w, h       int // pixels
	frame      *canvas
	background []byte // shadow and card, copied in before each frame
	bgKey      [3]int
	scale      float32
	// scaleOverride renders at a fixed scale (bench screenshots at 2x).
	scaleOverride float32
	x, y          int32 // window position, pixels

	hits           []hit
	hover, pressed string
	tracking       bool
	timer          bool
	// Motion (TyperView's animations): the result on screen and when it appeared (zero: shown still), the progress
	// bar moving from barFrom to barTo since barAt, and whether the frame timer runs.
	result         *typer.RoundResult
	resultAt       time.Time
	barFrom, barTo float32
	barAt          time.Time
	// The sliding caret: the start of the cursor's line, and its column moving from caretFrom to caretTo since caretAt.
	caretLine          int
	caretFrom, caretTo float32
	caretAt            time.Time
	frames             bool
	// The ghost: its place in the last full frame, the frame's rows there without it (from row ghostTop on), the pixels
	// it covers now, and the period of its own timer in ms (0: stopped). See slideGhost.
	ghostTrack    rectF
	ghostTop      int
	ghostUnder    []byte
	ghostAt       rect
	slideEvery    uintptr
	motion        bool // the last full frame was drawn with animations on
	last          shown
	noBitmap      uintptr // what dc holds while there is no frame
	highSurrogate uint16
	dirty         bool
	// Render timing, reported and reset by the bench's "stats".
	renderN              int
	renderSum, renderMax time.Duration
	slideN               int
	slideSum             time.Duration
}

var now = time.Now

func (p *panel) create() {
	class := wstr("AiberTyperPanel")
	instance, _, _ := pGetModuleHandleW.Call(0)
	cursor, _, _ := pLoadCursorW.Call(0, idcArrow)
	wc := wndClassEx{WndProc: syscall.NewCallback(p.wndProc), Instance: instance, Cursor: cursor, ClassName: class}
	wc.Size = uint32(unsafe.Sizeof(wc))
	pRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))
	p.hwnd, _, _ = pCreateWindowExW.Call(wsExLayered|wsExToolWindow|wsExTopmost, uintptr(unsafe.Pointer(class)),
		uintptr(unsafe.Pointer(wstr("Aiber Typer"))), wsPopup, 0, 0, 1, 1, 0, 0, instance, 0)
	screen, _, _ := pGetDC.Call(0)
	p.dc, _, _ = pCreateCompatibleDC.Call(screen)
	pReleaseDC.Call(0, screen)
}

func (p *panel) visible() bool {
	r, _, _ := pIsWindowVisible.Call(p.hwnd)
	return r != 0
}

func (p *panel) dpiScale() float32 {
	if p.scaleOverride > 0 {
		return p.scaleOverride
	}
	dpi, _, _ := pGetDpiForWindow.Call(p.hwnd)
	if dpi == 0 {
		dpi = 96
	}
	return float32(dpi) / 96
}

// invalidate asks for one redraw once the current message is handled, however many changes it made.
func (p *panel) invalidate() {
	if !p.dirty {
		p.dirty = true
		pPostMessageW.Call(p.hwnd, wmAppRender, 0, 0)
	}
}

// render puts a new frame on screen: only the areas that changed since the last one (see partial.go), or a whole one,
// which lays the screen out first and resizes the window to the card.
func (p *panel) render() {
	p.dirty = false
	start := now()
	s := p.app.session
	p.scale = p.dpiScale()
	p.track(start)
	v := &view{c: p.frame, app: p.app, s: s, ox: shadowMargin, oy: shadowMargin, hover: p.hover, pressed: p.pressed, at: start,
		age: p.resultAge(start), bar: p.barShown(start), caret: p.caretShown(start)}
	areas, partial := p.changes(p.screenKey(start, p.w, p.h), v)
	settled := v.age >= resultMotion || !s.IsRecord && v.age >= countUp // only a record moves on after the count
	if partial && len(areas) == 0 {
		p.last.settled = settled
		p.updateTimer()
		return
	}
	lt := time.Now()
	if partial {
		for _, r := range areas {
			p.restore(r)
		}
		v.only = areas
		p.frame.clipTo(areas)
	} else {
		p.wholeFrame(start)
		v.c = p.frame
	}
	labMark(0, &lt)
	v.draw()
	labMark(1, &lt)
	p.hits = v.hits
	if partial {
		p.frame.clipTo(nil)
	}
	gdip("GdipFlush", p.frame.g, 1)
	labMark(2, &lt)
	p.ghostTrack = v.ghostTrack
	p.keepUnderGhost()
	p.drawGhost(start)
	p.last = shown{key: p.screenKey(start, p.w, p.h), valid: true, typed: append(p.last.typed[:0], s.Round.Typed()...), caret: v.caret, bar: v.bar,
		settled: settled, layout: v.layout}
	if s.Result != nil {
		p.last.number = heroNumber(s.Result, v.age)
	} else {
		p.last.stats = v.statsKey()
	}
	labMark(3, &lt)
	if partial {
		for _, r := range areas {
			p.presentPart(r)
		}
	} else {
		p.present()
	}
	labMark(4, &lt)
	p.updateTimer()
	labMark(5, &lt)
	p.rendered(now().Sub(start))
}

// wholeFrame sizes the window to the card and puts the empty card in the frame.
func (p *panel) wholeFrame(t time.Time) {
	dry := &view{c: measurer, dry: true, app: p.app, s: p.app.session, at: t}
	cardH := dry.draw()
	w := int((cardWidth + 2*shadowMargin) * p.scale)
	h := int((cardH + 2*shadowMargin) * p.scale)
	if w != p.w || h != p.h {
		p.resize(w, h)
	}
	key := [3]int{w, h, int(p.scale * 100)}
	if p.bgKey != key || p.background == nil {
		p.frame.clear()
		drawBackground(p.frame, cardH)
		gdip("GdipFlush", p.frame.g, 1)
		p.background = append(p.background[:0], unsafe.Slice((*byte)(p.bits), w*h*4)...)
		p.bgKey = key
	} else {
		copy(unsafe.Slice((*byte)(p.bits), w*h*4), p.background)
	}
}

// rendered counts a frame for the bench.
func (p *panel) rendered(d time.Duration) {
	p.renderN++
	p.renderSum += d
	p.renderMax = max(p.renderMax, d)
}

// dibSection is a top-down 32-bit bitmap of w × h pixels and its pixels.
func dibSection(dc uintptr, w, h int) (uintptr, unsafe.Pointer) {
	bi := bitmapInfoHeader{Width: int32(w), Height: -int32(h), Planes: 1, BitCount: 32}
	bi.Size = uint32(unsafe.Sizeof(bi))
	var bits unsafe.Pointer
	dib, _, _ := pCreateDIBSection.Call(dc, uintptr(unsafe.Pointer(&bi)), 0, uintptr(unsafe.Pointer(&bits)), 0, 0)
	return dib, bits
}

func (p *panel) resize(w, h int) {
	if p.frame != nil {
		p.frame.close()
	}
	old := p.dib
	var bits unsafe.Pointer
	p.dib, bits = dibSection(p.dc, w, h)
	before, _, _ := pSelectObject.Call(p.dc, p.dib)
	if old != 0 {
		pDeleteObject.Call(old) // only once deselected: DeleteObject refuses a bitmap selected into a DC
	} else {
		p.noBitmap = before
	}
	p.bits, p.w, p.h = bits, w, h
	p.frame = newCanvas(newBitmap(w, h, pixelFormat32bppPARGB, bits), p.scale)
	p.background = nil
}

// release gives back the frame and what it is made from while the panel is hidden, which is nearly always: about 3 MB,
// four times that on a monitor at 200 %. The next render makes them again.
func (p *panel) release() {
	if p.frame == nil {
		return
	}
	p.frame.close()
	pSelectObject.Call(p.dc, p.noBitmap)
	pDeleteObject.Call(p.dib)
	p.frame, p.dib, p.bits, p.w, p.h = nil, 0, nil, 0, 0
	p.background, p.ghostUnder, p.last = nil, nil, shown{}
	dropBlurredLines()
	debug.FreeOSMemory()
}

func (p *panel) present() {
	pos := point{p.x, p.y}
	sz := size{int32(p.w), int32(p.h)}
	src := point{}
	blend := blendFunction{AlphaFormat: 1, SourceConstantAlpha: 255} // AC_SRC_ALPHA
	pUpdateLayeredWindow.Call(p.hwnd, 0, uintptr(unsafe.Pointer(&pos)), uintptr(unsafe.Pointer(&sz)), p.dc,
		uintptr(unsafe.Pointer(&src)), 0, uintptr(unsafe.Pointer(&blend)), ulwAlpha)
}

// pixels is the frame's rows from top on, n bytes.
func (p *panel) pixels(top, n int) []byte {
	return unsafe.Slice((*byte)(unsafe.Add(p.bits, top*p.w*4)), n)
}

// keepUnderGhost copies the rows of the finished frame that the ghost moves over, still without it.
func (p *panel) keepUnderGhost() {
	p.ghostUnder, p.ghostAt = p.ghostUnder[:0], rect{}
	if p.ghostTrack.W == 0 {
		return
	}
	p.ghostTop = int(p.ghostTrack.Y * p.scale)
	bottom := min(p.h, int((p.ghostTrack.Y+p.ghostTrack.H)*p.scale)+1)
	p.ghostUnder = append(p.ghostUnder, p.pixels(p.ghostTop, (bottom-p.ghostTop)*p.w*4)...)
}

// drawGhost draws the ghost on the frame where the recent pace would be at t. Without animations it stands where Ghost
// says and moves on the 500 ms stats tick.
func (p *panel) drawGhost(t time.Time) {
	place := p.app.session.GhostSliding
	if !p.motion {
		place = p.app.session.Ghost
	}
	ghost, ok := place(t)
	if !ok || len(p.ghostUnder) == 0 {
		return
	}
	x := p.ghostTrack.X + (p.ghostTrack.W-2)*float32(ghost)
	p.frame.fillRound(x, p.ghostTrack.Y, 2, p.ghostTrack.H, 1, gFg.times(0.5))
	gdip("GdipFlush", p.frame.g, 1)
	rows := len(p.ghostUnder) / (p.w * 4)
	p.ghostAt = rect{int32(x * p.scale), int32(p.ghostTop), int32((x+2)*p.scale) + 1, int32(p.ghostTop + rows)}
}

// slideGhost moves the ghost alone: it puts back the pixels it covered, draws it at its new place and gives the window
// only the pixels in between. The Mac app leaves the slide to the window server; a full frame for each step would cost
// about twenty times this.
func (p *panel) slideGhost() {
	if p.dirty || len(p.ghostUnder) == 0 {
		return // a full frame is on its way, or the screen has no ghost
	}
	start := now()
	old := p.ghostAt
	from, n := int(old.Left)*4, int(old.Right-old.Left)*4
	frame := p.pixels(p.ghostTop, len(p.ghostUnder))
	for row := 0; row < len(frame); row += p.w * 4 {
		copy(frame[row+from:row+from+n], p.ghostUnder[row+from:])
	}
	p.drawGhost(start)
	changed := p.ghostAt
	if n > 0 {
		changed.Left, changed.Right = min(old.Left, changed.Left), max(old.Right, changed.Right)
	}
	p.presentPart(changed)
	p.slideN++
	p.slideSum += now().Sub(start)
}

// presentPart puts only the pixels in r of the frame on screen.
func (p *panel) presentPart(r rect) {
	sz := size{int32(p.w), int32(p.h)}
	src := point{}
	blend := blendFunction{AlphaFormat: 1, SourceConstantAlpha: 255} // AC_SRC_ALPHA
	info := updateLayeredWindowInfo{SizeOf: &sz, SrcDC: p.dc, Src: &src, Blend: &blend, Flags: ulwAlpha, Dirty: &r}
	info.Size = uint32(unsafe.Sizeof(info))
	if ok, _, _ := pUpdateLayeredWindowIndirect.Call(p.hwnd, uintptr(unsafe.Pointer(&info))); ok == 0 {
		p.present()
	}
}

// center places the window on the monitor under the mouse, a little above the middle like NSWindow.center().
func (p *panel) center() {
	var pt point
	pGetCursorPos.Call(uintptr(unsafe.Pointer(&pt)))
	mon, _, _ := pMonitorFromPoint.Call(uintptr(*(*uint64)(unsafe.Pointer(&pt))), 2) // nearest
	mi := monitorInfo{}
	mi.Size = uint32(unsafe.Sizeof(mi))
	pGetMonitorInfoW.Call(mon, uintptr(unsafe.Pointer(&mi)))
	work := mi.Work
	p.x = work.Left + (work.Right-work.Left-int32(p.w))/2
	p.y = work.Top + (work.Bottom-work.Top-int32(p.h))*2/5
}

// Durations of the animations, as in TyperView: the progress bar's move and the results (count, tag, burst).
const (
	barMove      = 80 * time.Millisecond
	caretMove    = 80 * time.Millisecond
	countUp      = 600 * time.Millisecond
	resultMotion = 1200 * time.Millisecond
)

// ghostTimer is the timer of slideGhost; every other one draws a full frame.
const ghostTimer = 3

// track starts the animations a change calls for: the results appearing, the progress bar moving to a new width.
// With client-area animations off in Windows, everything shows at once.
func (p *panel) track(t time.Time) {
	s := p.app.session
	motion := p.app.motion()
	p.motion = motion
	if s.Result != p.result {
		p.result, p.resultAt = s.Result, time.Time{}
		if s.Result != nil && motion {
			p.resultAt = t
		}
	}
	progress := float32(0)
	if s.Result == nil && len(s.Round.Target) > 0 {
		progress = float32(len(s.Round.Typed())) / float32(len(s.Round.Target))
	}
	if progress != p.barTo {
		p.barFrom, p.barTo, p.barAt = p.barShown(t), progress, t
		if !motion || s.Result != nil {
			p.barFrom = progress
		}
	}
	// The caret slides along its line and jumps to another line (which is also when the line window scrolls).
	line, column := -1, float32(0)
	if s.Result == nil {
		cursor, lines := len(s.Round.Typed()), wrapped(s.Round.Target)
		if i := lineAt(lines, cursor); i >= 0 {
			line, column = lines[i].Lo, float32(cursor-lines[i].Lo)
		}
	}
	if line != p.caretLine || column != p.caretTo {
		p.caretFrom, p.caretTo, p.caretAt = p.caretShown(t), column, t
		if !motion || line != p.caretLine {
			p.caretFrom = column
		}
		p.caretLine = line
	}
}

// caretShown is the column of the sliding caret at t.
func (p *panel) caretShown(t time.Time) float32 {
	return p.slide(p.caretFrom, p.caretTo, float64(t.Sub(p.caretAt))/float64(caretMove), mono(textSize, false).advance)
}

// resultAge is how long the results have been on screen; a still result is past every animation.
func (p *panel) resultAge(t time.Time) time.Duration {
	if p.resultAt.IsZero() {
		return resultMotion
	}
	return t.Sub(p.resultAt)
}

// barShown is the fraction of the progress bar filled at t.
func (p *panel) barShown(t time.Time) float32 {
	return p.slide(p.barFrom, p.barTo, float64(t.Sub(p.barAt))/float64(barMove), cardWidth-2*28)
}

// slide is the place at x (0 to 1) of a move from one value to another, a unit being that many DIPs wide. It arrives as
// soon as less than a fifth of a pixel is left: the last steps of the curve would cost whole frames to show nothing.
func (p *panel) slide(from, to float32, x float64, unit float32) float32 {
	left := (to - from) * float32(1-easeOut(x))
	if max(left, -left)*unit*p.scale < 0.2 {
		return to
	}
	return to - left
}

// settle ends every animation at once (bench screenshots show the final frame).
func (p *panel) settle() {
	p.resultAt, p.barFrom, p.caretFrom = time.Time{}, p.barTo, p.caretTo
}

// updateTimer ticks twice a second only while the stats can change on screen: visible, round started, not finished.
// A second timer draws frames only while an animation runs, and a third one slides the ghost until it reaches the end.
func (p *panel) updateTimer() {
	s := p.app.session
	t := now()
	_, started := s.Round.Live(t)
	want := s.Visible && started && s.Result == nil && !s.Picking
	switch {
	case want && !p.timer:
		pSetTimer.Call(p.hwnd, 1, 500, 0)
	case !want && p.timer:
		pKillTimer.Call(p.hwnd, 1)
	}
	p.timer = want
	ghost, shown := s.GhostSliding(t)
	every := uintptr(0)
	if want && shown && ghost < 1 && p.motion {
		// Steps of about three quarters of a pixel look continuous (the edges are antialiased); shorter ones only cost
		// wakeups. The system clock rounds the period up to 15.6 ms ticks.
		step := s.GhostPeriod(0.75 / float64(p.ghostTrack.W*p.scale))
		every = uintptr(min(max(step.Milliseconds(), 30), 120))
	}
	switch {
	case every != 0 && every != p.slideEvery:
		pSetTimer.Call(p.hwnd, ghostTimer, every, 0) // replaces the one running
	case every == 0 && p.slideEvery != 0:
		pKillTimer.Call(p.hwnd, ghostTimer)
	}
	p.slideEvery = every
	frames := s.Visible && !(p.last.settled && p.last.bar == p.barTo && p.last.caret == p.caretTo)
	switch {
	case frames && !p.frames:
		pSetTimer.Call(p.hwnd, 2, 15, 0)
	case !frames && p.frames:
		pKillTimer.Call(p.hwnd, 2)
	}
	p.frames = frames
}

func (p *panel) hitAt(lparam uintptr, screen bool) (hit, bool) {
	x, y := float32(loword(lparam)), float32(hiword(lparam))
	if screen {
		x, y = x-float32(p.x), y-float32(p.y)
	}
	x, y = x/p.scale, y/p.scale
	for i := len(p.hits) - 1; i >= 0; i-- {
		h := p.hits[i]
		if x >= h.x && x < h.x+h.w && y >= h.y && y < h.y+h.h {
			return h, true
		}
	}
	return hit{}, false
}

func (p *panel) setHover(id string) {
	if p.hover != id {
		p.hover = id
		p.invalidate()
	}
}

func (p *panel) wndProc(hwnd, m, wparam, lparam uintptr) uintptr {
	switch m {
	case wmAppRender:
		if p.visible() { // a hidden panel draws again when it is shown
			p.render()
		}
		return 0
	case wmTimer:
		if wparam == ghostTimer {
			p.slideGhost()
		} else {
			p.render()
		}
		return 0
	case wmNCHitTest:
		if _, ok := p.hitAt(lparam, true); ok {
			return htClient
		}
		// The card's background drags the panel, like isMovableByWindowBackground.
		return htCaption
	case wmSetCursor:
		cursor := uintptr(idcArrow)
		if loword(lparam) == htClient && p.hover != "" {
			cursor = idcHand
		}
		c, _, _ := pLoadCursorW.Call(0, cursor)
		pSetCursor.Call(c)
		return 1
	case wmMouseMove:
		if !p.tracking {
			tme := trackMouseEvent{Flags: tmeLeave, Track: hwnd}
			tme.Size = uint32(unsafe.Sizeof(tme))
			pTrackMouseEvent.Call(uintptr(unsafe.Pointer(&tme)))
			p.tracking = true
		}
		h, _ := p.hitAt(lparam, false)
		p.setHover(h.id)
		return 0
	case wmMouseLeave:
		p.tracking = false
		p.setHover("")
		return 0
	case wmLButtonDown:
		h, _ := p.hitAt(lparam, false)
		p.pressed = h.id
		return 0
	case wmLButtonUp:
		h, ok := p.hitAt(lparam, false)
		if ok && h.id == p.pressed && h.action != nil {
			// A click can replace the button under the mouse: clear the hover before acting.
			p.hover = ""
			h.action()
			p.invalidate()
		}
		p.pressed = ""
		return 0
	case wmKeyDown, wmSysKeyDown:
		if p.key(int(wparam)) {
			return 0
		}
	case wmChar:
		p.char(uint16(wparam))
		return 0
	case wmSysChar:
		return 0 // Alt+key types nothing, and must not beep
	case wmActivate:
		// Hides when another window becomes active, like hidesOnDeactivate.
		if wparam&0xFFFF == waInactive && p.visible() {
			p.app.hide(false)
		}
		return 0
	case wmClose:
		p.app.hide(true) // Alt+F4
		return 0
	case wmDpiChanged:
		p.render()
		return 0
	case wmMove:
		// Dragged by the card's background: later frames go where the user left the panel.
		p.x, p.y = loword(lparam), hiword(lparam)
		return 0
	}
	r, _, _ := pDefWindowProcW.Call(hwnd, m, wparam, lparam)
	return r
}

// key performs what typer.PanelKey maps vk to; false lets the key through to WM_CHAR.
func (p *panel) key(vk int) bool {
	s := p.app.session
	a := typer.PanelKey(vk, keyDown(typer.VKControl), keyDown(typer.VKShift), keyDown(typer.VKMenu), s.Picking)
	if a.Kind == typer.Pass {
		return false
	}
	p.perform(a)
	return true
}

// perform does a panel action and redraws; the bench drives its key steps through it too.
func (p *panel) perform(a typer.PanelAction) {
	s := p.app.session
	switch a.Kind {
	case typer.Ignore:
	case typer.Hide:
		p.app.hide(true)
	case typer.OpenPicker:
		s.OpenPicker()
	case typer.ToggleLanguage:
		s.ToggleLanguage()
	case typer.NewRoundKey:
		s.NewRound()
	case typer.ClosePicker:
		s.ClosePicker()
	case typer.Choose:
		s.ChoosePicked()
	case typer.Delete:
		s.DeleteInPicker()
	case typer.Favorite:
		s.ToggleFavoritePicked()
	case typer.ImportCollections:
		p.app.importCollections()
	case typer.Move:
		s.MovePicker(a.Step)
	}
	p.invalidate()
}

// char types one UTF-16 unit from WM_CHAR. Dead keys arrive already composed (´ then a gives á).
func (p *panel) char(u uint16) {
	if utf16.IsSurrogate(rune(u)) && u < 0xDC00 {
		p.highSurrogate = u
		return
	}
	r := rune(u)
	if p.highSurrogate != 0 {
		r = utf16.DecodeRune(rune(p.highSurrogate), r)
		p.highSurrogate = 0
	}
	s := p.app.session
	if s.Picking {
		s.TypeInPicker(string(r)) // Backspace is handled as a key
		p.invalidate()
		return
	}
	typed := s.Round.Typed()
	switch {
	case r == 0x08: // Backspace
		if len(typed) > 0 {
			s.Type(string(typed[:len(typed)-1]), now())
		}
	case r == 0x7F: // Ctrl+Backspace deletes the word before the cursor, as in a text field
		end := len(typed)
		for end > 0 && typed[end-1] == ' ' {
			end--
		}
		for end > 0 && typed[end-1] != ' ' {
			end--
		}
		s.Type(string(typed[:end]), now())
	case r < 0x20:
		return
	default:
		s.Type(string(typed)+string(r), now())
	}
	if s.Result != nil {
		p.app.setTray(false) // the round just ended: clear the reminder dot
	}
	p.invalidate()
}
