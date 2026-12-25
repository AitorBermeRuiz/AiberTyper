//go:build windows

package main

import (
	"path/filepath"
	"testing"
	"time"

	"aibertyper/typer"
)

func TestRankingRefresh(t *testing.T) {
	t.Setenv("AIBER_RANKING_URL", "http://127.0.0.1:1") // nothing listens: only the requests started count
	clock := time.Now()
	now = func() time.Time { return clock }
	defer func() { now = time.Now }()
	dir := t.TempDir()
	settings := typer.LoadSettings(filepath.Join(dir, "settings.json"))
	a := &app{bench: &bench{}, settings: settings, settingsWin: &settingsWindow{},
		session: typer.NewSession(typer.NewHistory(filepath.Join(dir, "history.json")), dir, settings)}
	a.startRanking()
	r := a.ranking
	loads := func(what string, want bool, do func()) {
		t.Helper()
		before := r.load
		do()
		if (r.load > before) != want {
			t.Errorf("%s: reads the ranking = %v, want %v", what, r.load > before, want)
		}
	}
	r.open()
	if r.loading {
		t.Error("without a name the tab reads the ranking")
	}
	typeIn := func(s string) func() { return func() { r.edit(func(f *typer.NameField) { f.Insert(s) }) } }
	loads("the first letter", true, typeIn("A"))
	loads("the next letter", false, typeIn("i"))
	loads("coming back at once", false, r.open)
	clock = clock.Add(2 * boardAge)
	loads("a letter over an old board", false, typeIn("t"))
	loads("coming back later", true, r.open)
	r.stale = true
	loads("coming back after a round", true, r.open)
	r.failed = true
	loads("coming back after a failure", true, r.open)
}
