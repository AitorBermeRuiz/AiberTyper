//go:build windows

package main

import (
	"math"
	"slices"
	"time"
	"unsafe"

	"aibertyper/typer"
)

// Partial frames. A keystroke, a step of the caret or a stats tick changes a line of text, two numbers and the progress
// bar, not the whole card: render redraws only the areas those take, with everything else clipped out, and gives the
// window only those pixels. The drawing code is the same as for a whole frame (TestPartialFrames compares both).

// screenKey is what a whole frame depends on, apart from what changes tracks in it: another key means a whole new frame.
type screenKey struct {
	w, h, scale         int
	picking             bool
	result              *typer.RoundResult
	hover, pressed      string
	round               int
	lang                typer.Lang
	collection          string
	window              typer.Window // of the text: which lines show
	source              string
	welcome, hotKeyOK   bool
	hotKey              typer.HotKey
	smoothCaret, motion bool
	highContrast        bool
	year, day           int // the results count today's rounds
}

// shown is what the last frame showed, to tell what the next one changes. Its areas are in pixels of the window.
type shown struct {
	key        screenKey
	valid      bool
	typed      []rune
	caret, bar float32
	stats      string
	number     string // the WPM counting up in the results
	settled    bool   // the results had no motion left
	layout     layout
}

// layout is where a frame drew the parts that change on their own, in DIPs of the window.
type layout struct {
	lines map[int]rectF // by line of the round
	stats rectF
	bar   rectF
	hero  rectF // the WPM, its tag and the burst
}

func (p *panel) screenKey(t time.Time, w, h int) screenKey {
	s := p.app.session
	k := screenKey{w: w, h: h, scale: int(p.scale * 100), picking: s.Picking, result: s.Result, hover: p.hover, pressed: p.pressed,
		round: s.RoundNumber, lang: s.Lang, collection: s.Collection.Name, welcome: s.Welcome, hotKeyOK: p.app.hotKeyOK, hotKey: p.app.hotKey,
		smoothCaret: s.SmoothCaret(), motion: p.motion, highContrast: highContrast, year: t.Year(), day: t.YearDay()}
	if s.Result == nil {
		k.window = typer.LineWindow(wrapped(s.Round.Target), len(s.Round.Typed()), 3)
		k.source, _ = s.Round.Source()
	}
	return k
}

// changes returns the areas that differ from the last frame, none when it still holds; false when the whole frame does.
func (p *panel) changes(key screenKey, v *view) ([]rect, bool) {
	last := &p.last
	if !last.valid || p.background == nil || key.picking || key != last.key {
		return nil, false
	}
	var areas []rect
	add := func(r rectF) {
		if r.W > 0 {
			areas = append(areas, p.pixelRect(r))
		}
	}
	if key.result != nil {
		if last.settled {
			return nil, true
		}
		number := heroNumber(key.result, v.age)
		if number != last.number || v.s.IsRecord {
			add(last.layout.hero)
		}
		return areas, true
	}
	typed := v.s.Round.Typed()
	if !slices.Equal(typed, last.typed) {
		// The lines from the first character that differs to the cursor of either frame. Whole: the text after the cursor
		// is drawn from there on, and from another start its letters move a hair.
		lo := 0
		for lo < min(len(typed), len(last.typed)) && typed[lo] == last.typed[lo] {
			lo++
		}
		hi := max(len(typed), len(last.typed))
		for i, line := range wrapped(v.s.Round.Target) {
			if line.Lo <= hi && lo < line.Hi {
				if r, ok := last.layout.lines[i]; ok {
					add(r)
				} else if line.Lo <= lo {
					return nil, false // a change on a line that is out of sight
				}
			}
		}
	} else if v.caret != last.caret {
		// Only the pixels the caret leaves and takes.
		if r, ok := last.layout.lines[lineAt(wrapped(v.s.Round.Target), len(typed))]; ok {
			from, to := min(v.caret, last.caret), max(v.caret, last.caret)+1
			advance := mono(textSize, false).advance
			add(rectF{r.X + lineMargin + from*advance - 1, r.Y, (to-from)*advance + 2, r.H})
		}
	}
	if v.statsKey() != last.stats {
		add(last.layout.stats)
	}
	// The ghost is drawn over the finished frame, so the bar under it comes back with it.
	if _, ghost := v.s.Ghost(v.at); v.bar != last.bar || ghost || p.ghostAt != (rect{}) {
		add(last.layout.bar)
	}
	return areas, true
}

// lineAt is the index of the line with the character i, -1 past the end.
func lineAt(lines []typer.Span, i int) int {
	return slices.IndexFunc(lines, func(l typer.Span) bool { return l.Lo <= i && i < l.Hi })
}

// lineMargin is what the area of a line of text takes on each side of it: a long run drifts from the grid by a few pixels.
const lineMargin = 16

// pixelRect is r in whole pixels, inside the window.
func (p *panel) pixelRect(r rectF) rect {
	floor := func(x float32) int32 { return int32(math.Floor(float64(x * p.scale))) }
	ceil := func(x float32) int32 { return int32(math.Ceil(float64(x * p.scale))) }
	return rect{max(0, floor(r.X)), max(0, floor(r.Y)), min(int32(p.w), ceil(r.X+r.W)), min(int32(p.h), ceil(r.Y+r.H))}
}

// restore puts the empty card back in r.
func (p *panel) restore(r rect) {
	stride := p.w * 4
	from, n := int(r.Left)*4, int(r.Right-r.Left)*4
	frame := p.pixels(0, p.h*stride)
	for y := int(r.Top); y < int(r.Bottom); y++ {
		i := y*stride + from
		copy(frame[i:i+n], p.background[i:i+n])
	}
}

// clipTo limits drawing to areas, in pixels; none lifts the limit.
func (c *canvas) clipTo(areas []rect) {
	if len(areas) == 0 {
		c.unclip()
		return
	}
	// Clipping goes through the canvas scale: without it the edges fall on whole pixels.
	gdip("GdipResetWorldTransform", c.g)
	for i, r := range areas {
		mode := uintptr(2) // union
		if i == 0 {
			mode = 0 // replace
		}
		gdip("GdipSetClipRectI", c.g, uintptr(r.Left), uintptr(r.Top), uintptr(r.Right-r.Left), uintptr(r.Bottom-r.Top), mode)
	}
	gdip("GdipScaleWorldTransform", c.g, f32(c.scale), f32(c.scale), 0)
}

// skip tells that nothing of a shape at (x, y) of the card would show: a dry layout, or outside the areas being redrawn.
func (v *view) skip(x, y, w, h float32) bool {
	if v.dry {
		return true
	}
	if v.only == nil {
		return false
	}
	const edge = 2 // antialiased edges and letters that lean out of their box
	s := v.c.scale
	l, t, r, b := (v.ox+x-edge)*s, (v.oy+y-edge)*s, (v.ox+x+w+edge)*s, (v.oy+y+h+edge)*s
	for _, a := range v.only {
		if l < float32(a.Right) && r > float32(a.Left) && t < float32(a.Bottom) && b > float32(a.Top) {
			return false
		}
	}
	return true
}

// wrapped is the round's text in lines. The last one is kept: every frame asks for it.
var wrappedText struct {
	target []rune
	lines  []typer.Span
}

func wrapped(target []rune) []typer.Span {
	w := &wrappedText
	if len(target) == 0 {
		return nil
	}
	if len(w.target) != len(target) || unsafe.SliceData(w.target) != unsafe.SliceData(target) {
		w.target, w.lines = target, typer.WrapLines(target, charsPerLine)
	}
	return w.lines
}
