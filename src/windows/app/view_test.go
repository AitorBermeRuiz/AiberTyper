//go:build windows

package main

import (
	"reflect"
	"testing"
)

func TestWrapAt(t *testing.T) {
	runes := func(s string) float32 { return float32(len([]rune(s))) } // one unit per character
	// The achievement tag of a first round at 82 wpm: it breaks only after a comma, never inside a name.
	for _, c := range []struct {
		s    string
		w    float32
		want []string
	}{
		{"LOGRO: Primera ronda, Sin errores, 50 ppm, 60 ppm, 80 ppm", 30,
			[]string{"LOGRO: Primera ronda", "Sin errores, 50 ppm, 60 ppm", "80 ppm"}},
		{"LOGRO: Sin errores, 60 ppm, 80 ppm", 40, []string{"LOGRO: Sin errores, 60 ppm, 80 ppm"}},
		{"LOGRO: Racha de 30 días", 5, []string{"LOGRO: Racha de 30 días"}}, // a name wider than the line stays whole
	} {
		if got := wrapAt(c.s, ", ", c.w, runes); !reflect.DeepEqual(got, c.want) {
			t.Errorf("wrapAt(%q, %v) = %q, want %q", c.s, c.w, got, c.want)
		}
	}
}

func TestWrapAtKeepsNamesWhole(t *testing.T) {
	// wrapWidth splits at U+00A0 (strings.Fields); wrapAt must not, whatever measurement the font gives.
	runes := func(s string) float32 { return float32(len([]rune(s))) }
	got := wrapAt("LOGRO:\u00a0Primera\u00a0ronda, Sin\u00a0errores", ", ", 20, runes)
	want := []string{"LOGRO:\u00a0Primera\u00a0ronda", "Sin\u00a0errores"}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("wrapAt(…, 20) = %q, want %q", got, want)
	}
}

func TestWrapWidth(t *testing.T) {
	runes := func(s string) float32 { return float32(len([]rune(s))) } // one unit per character
	for _, c := range []struct {
		s    string
		w    float32
		want []string
	}{
		{"corto", 10, []string{"corto"}},
		{"no se pudo guardar el historial", 12, []string{"no se pudo", "guardar el", "historial"}},
		{"rename C:\\Users\\aitor\\history.json", 10, []string{"rename", "C:\\Users\\a", "itor\\histo", "ry.json"}},
		{"ñññ", 1, []string{"ñ", "ñ", "ñ"}},
	} {
		if got := wrapWidth(c.s, c.w, runes); !reflect.DeepEqual(got, c.want) {
			t.Errorf("wrapWidth(%q, %v) = %q, want %q", c.s, c.w, got, c.want)
		}
	}
}
