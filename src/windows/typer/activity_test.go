package typer

import (
	"path/filepath"
	"testing"
	"time"
)

func TestActivityDays(t *testing.T) {
	madrid, err := time.LoadLocation("Europe/Madrid")
	if err != nil {
		t.Fatal(err)
	}
	// Wednesday 1 April 2026; the clocks changed on Sunday 29 March.
	now := time.Date(2026, 4, 1, 10, 0, 0, 0, madrid)
	round := func(day, hour int) RoundResult {
		return RoundResult{Date: time.Date(2026, 3, day, hour, 30, 0, 0, madrid), Lang: ES, WPM: 50, Accuracy: 1, Seconds: 30}
	}
	rounds := []RoundResult{round(16, 0), round(29, 1), round(29, 23), round(32, 9)}
	for _, c := range []struct {
		first       time.Weekday
		start       string
		days, today int // today's row
	}{
		{time.Monday, "2026-03-16", 17, 2},
		{time.Sunday, "2026-03-15", 18, 3},
	} {
		days := ActivityDays(rounds, madrid, now, 3, c.first)
		if len(days) != c.days || (len(days)-1)%7 != c.today || days[0].Date.Format("2006-01-02") != c.start || days[0].Date.Weekday() != c.first {
			t.Fatalf("week from %v: %d days from %v", c.first, len(days), days[0].Date)
		}
		counts := map[string]int{}
		for i, d := range days {
			if i > 0 && d.Date.Format("2006-01-02") != days[i-1].Date.AddDate(0, 0, 1).Format("2006-01-02") {
				t.Errorf("day %d is %v after %v", i, d.Date, days[i-1].Date)
			}
			if d.Rounds > 0 {
				counts[d.Date.Format("01-02")] = d.Rounds
			}
		}
		if len(counts) != 3 || counts["03-16"] != 1 || counts["03-29"] != 2 || counts["04-01"] != 1 {
			t.Errorf("week from %v: rounds per day %v", c.first, counts)
		}
	}
}

func TestSessionForSettings(t *testing.T) {
	dir := t.TempDir()
	settings := filepath.Join(dir, "settings.json")
	h := NewHistory(filepath.Join(dir, "history.json"))
	s := NewSession(h, filepath.Join(dir, "Colecciones"), LoadSettings(settings))
	for _, a := range s.Achievements() {
		if !a.Date.IsZero() {
			t.Errorf("%s earned with no rounds", a.Name)
		}
	}
	at := time.Date(2026, 3, 16, 12, 0, 0, 0, time.Local)
	if err := h.Add(RoundResult{Date: at, Lang: ES, WPM: 61, Accuracy: 0.9, Seconds: 30}); err != nil {
		t.Fatal(err)
	}
	earned := map[string]time.Time{}
	list := s.Achievements()
	for i, a := range list {
		if a.Achievement != Achievements[i] {
			t.Errorf("achievement %d is %v", i, a.Achievement)
		}
		if !a.Date.IsZero() {
			earned[a.Name] = a.Date
		}
	}
	if len(list) != len(Achievements) || len(earned) != 3 || !earned["Primera ronda"].Equal(at) || !earned["60 ppm"].Equal(at) {
		t.Errorf("earned %v", earned)
	}
	// The star of the settings window keeps the picker's selection out of it, and is saved.
	s.ToggleFavorite("books")
	if s.SortedCollections()[0].ID != "books" || !savedFavorite(settings, "books") {
		t.Error("the favorite is not first or not saved")
	}
	s.ToggleFavorite("books")
	if s.Favorites["books"] || savedFavorite(settings, "books") {
		t.Error("the favorite is still there")
	}
}

func savedFavorite(path, id string) bool {
	for _, f := range LoadSettings(path).Favorites {
		if f == id {
			return true
		}
	}
	return false
}
