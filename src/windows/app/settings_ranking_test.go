//go:build windows

package main

import (
	"path/filepath"
	"testing"
	"time"

	"aibertyper/typer"
)

func newRanking(t *testing.T) *rankingTab {
	t.Setenv("AIBER_RANKING_URL", "http://127.0.0.1:1") // nothing listens: only the requests started count
	dir := t.TempDir()
	settings := typer.LoadSettings(filepath.Join(dir, "settings.json"))
	a := &app{bench: &bench{}, settings: settings, settingsWin: &settingsWindow{},
		session: typer.NewSession(typer.NewHistory(filepath.Join(dir, "history.json")), dir, settings)}
	a.startRanking()
	return a.ranking
}

func TestRankingRefresh(t *testing.T) {
	r := newRanking(t)
	clock := time.Now()
	now = func() time.Time { return clock }
	defer func() { now = time.Now }()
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

func TestRankingRoundSent(t *testing.T) {
	r := newRanking(t)
	r.edit(func(f *typer.NameField) { f.Insert("Ana") }) // its read is on its way
	before := r.load
	if r.sent(); r.load != before || !r.stale {
		t.Error("with the window closed a sent round must wait for the next opening")
	}
	w := r.a.settingsWin
	w.app, w.hwnd = r.a, 1
	if r.sent(); r.load != before {
		t.Error("another tab on screen reads the ranking")
	}
	for i, p := range r.a.settingsPages() {
		if p.title == rankingTitle {
			w.page = i
		}
	}
	if r.sent(); r.load != before+1 || r.stale {
		t.Error("the ranking on screen is not read again after a round, over the read on its way")
	}
}

func TestRankingPick(t *testing.T) {
	r := newRanking(t)
	s := r.a.session
	s.Lang, s.Collection = typer.ES, typer.General
	want := func(what string, lang typer.Lang, pack string) {
		t.Helper()
		if l, p := r.choice(); l != lang || p != pack {
			t.Errorf("%s: %s/%s, want %s/%s", what, l, p, lang, pack)
		}
	}
	r.pickLang(typer.EN)
	s.Collection = typer.BuiltIn[1]
	want("only the language picked", typer.EN, typer.BuiltIn[1].ID)
	r.lang = ""
	r.pickPack("books")
	s.Collection = typer.General
	want("only the collection picked", typer.ES, "books")
	s.Lang = typer.EN
	want("the session's language changed", typer.EN, "books")
}
