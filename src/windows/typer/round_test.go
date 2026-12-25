package typer

import (
	"math"
	"slices"
	"strings"
	"testing"
	"time"
)

// Ports of the Round checks in src/mac/Tests/main.swift: the keystrokes kept for the key stats and the speed curve.

type entry struct {
	text string
	at   float64 // seconds from t0
}

func typeAll(target string, entries ...entry) Round {
	r := NewRound([]Quote{{Text: target}})
	for _, e := range entries {
		r.Type(e.text, t0.Add(time.Duration(e.at*float64(time.Second))))
	}
	return r
}

// typedAt types text one character per entry of times.
func typedAt(text string, times ...float64) Round {
	var entries []entry
	for i, at := range times {
		entries = append(entries, entry{text[:i+1], at})
	}
	return typeAll(text, entries...)
}

func TestStrokes(t *testing.T) {
	// The "l" typed after an uncorrected error is not kept.
	watched := typeAll("hola", entry{"h", 0}, entry{"hx", 0}, entry{"hxl", 0}, entry{"hx", 0}, entry{"h", 0}, entry{"ho", 0})
	want := []Stroke{{'h', 'h', 0, 'o', 0}, {'o', 'x', 'h', 'l', 0}, {'o', 'o', 'h', 'l', 0}}
	if !slices.Equal(watched.Strokes(), want) {
		t.Errorf("strokes %v", watched.Strokes())
	}
	accent := typeAll("á", entry{"´", 0}, entry{"á", 0})
	if !slices.Equal(accent.Strokes(), []Stroke{{'á', 'á', 0, 0, 0}}) {
		t.Errorf("a composed dead key is one right keystroke: %v", accent.Strokes())
	}
	// An accent composed after a wrong letter changes no stroke: its position recorded none.
	late := typeAll("aá", entry{"x", 0}, entry{"x´", 0}, entry{"xá", 0})
	if !slices.Equal(late.Strokes(), []Stroke{{'a', 'x', 0, 'á', 0}}) {
		t.Errorf("late accent %v", late.Strokes())
	}
}

func TestStrokeTimes(t *testing.T) {
	for _, c := range []struct {
		name  string
		round Round
		want  []float64
	}{
		{"a gap over Pause is a pause and gets none",
			typeAll("hola mundo", entry{"h", 0}, entry{"ho", 0.15}, entry{"hol", 0.31}, entry{"hola", 2.9}, entry{"hola ", 3.05}), []float64{0, 0.15, 0.16, 0, 0.15}},
		{"a deletion is a keystroke, and of the characters that arrive together only the first is timed",
			typeAll("abcd", entry{"a", 0}, entry{"ax", 0.2}, entry{"a", 0.5}, entry{"abc", 0.6}), []float64{0, 0.2, 0.1, 0}},
		{"a clock set back gives no time", typeAll("abc", entry{"a", 0}, entry{"ab", -0.5}), []float64{0, 0}},
	} {
		got := c.round.Strokes()
		ok := len(got) == len(c.want)
		for i := 0; ok && i < len(got); i++ {
			ok = near(got[i].Time, c.want[i])
		}
		if !ok {
			t.Errorf("%s: %v, want times %v", c.name, got, c.want)
		}
	}
}

func TestSpeeds(t *testing.T) {
	var halves []float64
	for i := range 25 {
		halves = append(halves, float64(i)*0.5)
	}
	steady := typedAt(strings.Repeat("a", 25), halves...)
	dip := typedAt(strings.Repeat("a", 11), 0, 0.5, 1, 1.5, 2, 3, 4, 4.5, 5, 5.5, 6)
	short := typedAt("abcd", 0, 1, 2, 2.5)
	deleted := typeAll("abcdefghij", entry{"a", 0}, entry{"ab", 0.5}, entry{"abc", 1}, entry{"abcd", 1.5}, entry{"abcde", 2}, entry{"abc", 3}, entry{"abcd", 4})
	paused := typedAt("abcd", 0, 0.5, 7.5, 8)
	for _, c := range []struct {
		name        string
		round       Round
		speeds      []float64
		consistency float64 // negative: none
	}{
		{"steady", steady, []float64{24, 24, 24, 24, 24, 24}, 1}, // 4 chars / 5 / (2 s / 60)
		{"dip", dip, []float64{24, 12, 24}, 1 - math.Sqrt(32)/20},
		{"under two windows", short, []float64{14.4}, -1},
		{"a deletion never goes below 0", deleted, []float64{24, 0}, 0},
		{"empty windows in a pause", paused, []float64{6, 0, 0, 12}, 0},
		{"no keystroke", NewRound([]Quote{{Text: "ab"}}), nil, -1},
		{"one keystroke", typedAt("ab", 0), nil, -1},
	} {
		got := c.round.Speeds()
		ok := len(got) == len(c.speeds)
		for i := 0; ok && i < len(got); i++ {
			ok = near(got[i], c.speeds[i])
		}
		if !ok {
			t.Errorf("%s: speeds %v, want %v", c.name, got, c.speeds)
		}
		want := max(0, c.consistency)
		if got, found := c.round.Consistency(); found != (c.consistency >= 0) || !near(got, want) {
			t.Errorf("%s: consistency %v %v, want %v", c.name, got, found, c.consistency)
		}
	}
}
