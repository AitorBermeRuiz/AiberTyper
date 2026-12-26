//go:build windows

package main

import (
	"os"
	"bytes"
	"path/filepath"
	"testing"
	"time"

	"aibertyper/typer"
)

// Every frame drawn by areas is, pixel by pixel, the whole frame of the same moment: a round with mistakes and
// corrections, its caret, stats, bar and ghost, and the results of a record and of a round that is not one.
func TestPartialFrames(t *testing.T) {
	for _, scale := range []float32{1, 1.25, 2} {
		testPartialFrames(t, scale)
	}
}

func testPartialFrames(t *testing.T, scale float32) {
	loadUI()
	dir := t.TempDir()
	clock := time.Date(2026, 12, 1, 12, 0, 0, 0, time.Local)
	now = func() time.Time { return clock }
	defer func() { now = time.Now }()
	history := typer.NewHistory(filepath.Join(dir, "history.json"))
	for i, wpm := range []float64{50, 60, 55} {
		if err := history.Add(typer.RoundResult{Date: clock.AddDate(0, 0, i-3), Lang: typer.ES, WPM: wpm, Accuracy: 0.98, Seconds: 40}); err != nil {
			t.Fatal(err)
		}
	}
	a := &app{bench: &bench{}, settings: typer.LoadSettings(filepath.Join(dir, "settings.json"))}
	a.session = typer.NewSession(history, dir, a.settings)
	a.createOwner()
	a.panel = &panel{app: a, scaleOverride: scale}
	p := a.panel
	p.create()
	defer pDestroyWindow.Call(p.hwnd)
	defer pDestroyWindow.Call(a.owner)
	a.session.Visible = true

	partial, warm := 0, os.Getenv("LABCOLD") != ""
	frame := func(what string) {
		t.Helper()
		if !warm {
			p.render()
			return
		}
		areas, ok := p.changes(p.screenKey(clock, p.w, p.h), &view{s: a.session, at: clock, age: p.resultAge(clock), bar: p.barShown(clock), caret: p.caretShown(clock)})
		if ok && len(areas) > 0 {
			partial++
		}
		p.render()
		got := bytes.Clone(p.pixels(0, p.w*p.h*4))
		p.last.valid = false
		p.render()
		if want := p.pixels(0, p.w*p.h*4); !bytes.Equal(got, want) {
			first, count, most := -1, 0, 0
			for i := range got {
				if d := max(int(got[i])-int(want[i]), int(want[i])-int(got[i])); d > 0 {
					if first < 0 {
						first = i / 4
					}
					count, most = count+1, max(most, d)
				}
			}
			t.Fatalf("scale %v, %s: %d values of the frame differ from a whole one, by up to %d; the first at x %d, y %d of %d × %d, areas %v",
				scale, what, count, most, first%p.w, first/p.w, p.w, p.h, areas)
		}
	}
	play := func(gap time.Duration, mistakes bool) {
		target := a.session.Round.Target
		frame("start")
		for i, r := range target {
			if mistakes && i%17 == 9 {
				p.char('#')
				frame("mistake")
				clock = clock.Add(gap)
				p.char(0x08)
				frame("correction")
			}
			p.char(uint16(r))
			for step := time.Duration(0); step < gap && step < 100*time.Millisecond; step += 45 * time.Millisecond {
				frame("typing")
				clock = clock.Add(45 * time.Millisecond)
			}
			clock = clock.Add(max(0, gap-100*time.Millisecond))
		}
		if a.session.Result == nil {
			t.Fatal("the round did not end")
		}
		for range 32 {
			frame("results")
			clock = clock.Add(45 * time.Millisecond)
		}
	}
	// The first times Windows draws a screen after it starts, a few edges come out some levels apart, also when every frame
	// is whole. So nothing is compared until each screen, that of a record too, has been drawn at this scale.
	play(400*time.Millisecond, true)
	a.session.NewRound()
	play(100*time.Millisecond, false)
	a.session.NewRound()
	warm = true
	play(400*time.Millisecond, true) // slower than the history
	if a.session.IsRecord {
		t.Fatal("the slow round is a record")
	}
	a.session.NewRound()
	play(60*time.Millisecond, false)
	if !a.session.IsRecord {
		t.Fatal("the fast round is no record")
	}
	if partial < 200 {
		t.Errorf("only %d frames were drawn by areas", partial)
	}
}
