package typer

import (
	"encoding/json"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

// Ports of the ranking checks in src/mac/Tests/main.swift. Unlike the Mac app, a missing name means not taking part.

const rankDevice = "3f2504e0-4f89-41d3-9a0c-0305e82c3301"

func TestRankingScore(t *testing.T) {
	score := func(name, collection string, accuracy float64) (RankingScore, bool) {
		return NewRankingScore(name, collection, rankDevice, RoundResult{Date: t0, Lang: EN, WPM: 72.4, Accuracy: accuracy, Seconds: 30})
	}
	for _, c := range []struct {
		what, name, collection string
		accuracy               float64
		want                   bool
	}{
		{"no name", "", "general", 1, false},
		{"blank name", "  \n ", "general", 1, false},
		{"25 code points", strings.Repeat("a", 23) + "🇪🇸", "general", 1, false},
		{"24 code points", strings.Repeat("a", 24), "general", 1, true},
		{"control character", "Ai\ttor", "general", 1, false},
		{"only a format character", "\u200b", "general", 1, false},
		{"format character", "Ai\u202etor", "general", 1, false},
		{"file collection", "Aitor", "file:Mine.json", 1, false},
		{"unknown collection", "Aitor", "test", 1, false},
		{"under 95 %", "Aitor", "general", 0.949, false},
		{"95 %", "Aitor", "general", 0.95, true},
	} {
		if _, ok := score(c.name, c.collection, c.accuracy); ok != c.want {
			t.Errorf("%s: counts = %v, want %v", c.what, ok, c.want)
		}
	}
	got, _ := score("  Aitor ", "art-of-war", 0.97)
	body, _ := json.Marshal(got)
	want := `{"device":"` + rankDevice + `","name":"Aitor","lang":"en","collection":"art-of-war","wpm":72.4,"accuracy":0.97}`
	if string(body) != want {
		t.Errorf("body %s, want %s", body, want)
	}
}

func TestRankingSession(t *testing.T) {
	path := filepath.Join(t.TempDir(), "settings.json")
	var sent []RankingScore
	round := func() {
		dir := t.TempDir()
		s := NewSession(NewHistory(filepath.Join(dir, "history.json")), filepath.Join(dir, "Colecciones"), LoadSettings(path))
		s.SendScore = func(r RankingScore) { sent = append(sent, r) }
		s.Choose(General)
		s.Type(string(s.Round.Target[:1]), t0)
		s.Type(string(s.Round.Target), t0.Add(30*time.Second))
		if s.Result == nil {
			t.Fatal("the round did not finish")
		}
	}
	round()
	if saved := LoadSettings(path); len(sent) != 0 || saved.RankingName != "" || saved.RankingDevice != "" {
		t.Fatalf("without a name: sent %v, settings %+v", sent, saved)
	}
	dir := t.TempDir()
	s := NewSession(NewHistory(filepath.Join(dir, "history.json")), dir, LoadSettings(path))
	if s.SetRankingName("  "); s.InRanking() {
		t.Error("a blank name takes part")
	}
	if s.SetRankingName(" Aitor "); !s.InRanking() || LoadSettings(path).RankingName != " Aitor " {
		t.Error("the name is not saved")
	}
	round()
	round()
	device := LoadSettings(path).RankingDevice
	if !regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$`).MatchString(device) {
		t.Errorf("device %q", device)
	}
	if len(sent) != 2 || sent[0].Device != device || sent[1].Device != device || sent[0].Name != "Aitor" ||
		sent[0].Collection != "general" || sent[0].Accuracy != 1 || sent[0].WPM <= 0 {
		t.Errorf("sent %+v, device %s", sent, device)
	}
	s.SetRankingName("")
	round()
	if len(sent) != 2 {
		t.Error("an emptied name still sends")
	}
}

func TestRankingNameWriteFails(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "settings.json")
	s := NewSession(NewHistory(filepath.Join(dir, "history.json")), dir, LoadSettings(path))
	if err := s.SetRankingName("Ana"); err != nil {
		t.Fatal(err)
	}
	s.settings.path = filepath.Join(path, "settings.json") // inside a file: it cannot be written
	if s.SetRankingName("") == nil || s.InRanking() {
		t.Error("a name that could not be emptied on disk is not reported, or still takes part")
	}
	if s.SetRankingName("") == nil {
		t.Error("the same name again does not retry the write")
	}
	s.settings.path = path
	if err := s.SetRankingName(""); err != nil || LoadSettings(path).RankingName != "" {
		t.Errorf("the retry left %q on disk, %v", LoadSettings(path).RankingName, err)
	}
}

// The first score waits for a round whose device id reaches the disk: a lost id would be a second participant.
func TestRankingDeviceWriteFails(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "settings.json")
	s := NewSession(NewHistory(filepath.Join(dir, "history.json")), dir, LoadSettings(path))
	if err := s.SetRankingName("Ana"); err != nil {
		t.Fatal(err)
	}
	var sent []RankingScore
	s.SendScore = func(r RankingScore) { sent = append(sent, r) }
	round := func() {
		s.Choose(General)
		s.Type(string(s.Round.Target[:1]), t0)
		s.Type(string(s.Round.Target), t0.Add(30*time.Second))
	}
	s.settings.path = filepath.Join(path, "settings.json") // inside a file: it cannot be written
	round()
	if len(sent) != 0 || s.RankingDevice() != "" {
		t.Errorf("sent %v under the unsaved id %q", sent, s.RankingDevice())
	}
	s.settings.path = path
	round()
	if device := LoadSettings(path).RankingDevice; len(sent) != 1 || device == "" || sent[0].Device != device {
		t.Errorf("after the retry: sent %v, id on disk %q", sent, device)
	}
}

func TestRankingNotSentWhenNotSaved(t *testing.T) {
	s := newSession(t)
	s.SetRankingName("Aitor")
	s.SendScore = func(RankingScore) { t.Error("sent a round the history did not keep") }
	s.Choose(General)
	s.history = NewHistory(t.TempDir()) // a folder: reading and writing it fail
	s.Type(string(s.Round.Target[:1]), t0)
	s.Type(string(s.Round.Target), t0.Add(30*time.Second))
	if s.Note == "" {
		t.Fatal("the history was saved")
	}
}

func TestRankingBoard(t *testing.T) {
	b, err := ParseRankingBoard([]byte(`{"top": [{"rank": 1, "name": "Aitor", "wpm": 72.4, "accuracy": 0.97, "date": "2026-12-13T10:00:00.000Z", "mine": true}],
		"me": {"rank": 21, "name": "Yo", "wpm": 30, "accuracy": 0.96, "date": "2026-12-13T10:00:00.000Z", "mine": true}}`))
	if err != nil || len(b.Top) != 1 || b.Top[0] != (RankingRow{1, "Aitor", 72.4, 0.97, true}) || b.Me == nil || b.Me.Rank != 21 {
		t.Errorf("board %+v, %v", b, err)
	}
	if b, err := ParseRankingBoard([]byte(`{"top": [], "me": null}`)); err != nil || len(b.Top) != 0 || b.Me != nil {
		t.Errorf("empty board %+v, %v", b, err)
	}
	for _, bad := range []string{`{}`, `<html>`, ``, `{"error": "lang"}`} {
		if _, err := ParseRankingBoard([]byte(bad)); err == nil {
			t.Errorf("%q accepted", bad)
		}
	}
	if got := RankingPath(ES, "art-of-war", rankDevice); got != "/scores?collection=art-of-war&device="+rankDevice+"&lang=es" {
		t.Error(got)
	}
	if got := RankingPath(EN, "general", ""); got != "/scores?collection=general&lang=en" {
		t.Error(got)
	}
}

func TestNameField(t *testing.T) {
	f := NewNameField("Ator")
	f.Move(1)
	f.Insert("i\n\u200b")
	if string(f.Text) != "Aitor" || f.Cursor != 2 {
		t.Errorf("%q at %d", string(f.Text), f.Cursor)
	}
	f.Delete(true)
	f.Delete(false)
	if string(f.Text) != "Aor" || f.Cursor != 1 {
		t.Errorf("%q at %d", string(f.Text), f.Cursor)
	}
	f.Move(-3)
	f.Delete(false)
	f.Move(99)
	f.Delete(true)
	if string(f.Text) != "Aor" || f.Cursor != 3 {
		t.Errorf("%q at %d", string(f.Text), f.Cursor)
	}
	f.Insert(strings.Repeat("ñ", 40))
	if len(f.Text) != 24 || f.Cursor != 24 {
		t.Errorf("%d characters, cursor %d", len(f.Text), f.Cursor)
	}
	f.SelectAll()
	f.Insert("\t") // nothing to type keeps the text
	if len(f.Text) != 24 {
		t.Error("a refused character deleted the selection")
	}
	f.Insert("Yo")
	if string(f.Text) != "Yo" || f.Cursor != 2 || f.Selected {
		t.Errorf("%q at %d", string(f.Text), f.Cursor)
	}
	f.SelectAll()
	f.Delete(false)
	if len(f.Text) != 0 || f.Cursor != 0 {
		t.Errorf("%q left", string(f.Text))
	}
}
