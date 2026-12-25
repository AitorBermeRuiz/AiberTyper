package typer

import (
	"encoding/json"
	"math"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"
)

// repeat is count keystrokes on key, each typed as typed, after previous (0 for none) and with no time.
func repeat(key, typed, previous rune, count int) []Stroke {
	return slices.Repeat([]Stroke{{Expected: key, Typed: typed, Previous: previous}}, count)
}

// timedHits is count hits on key, each time seconds after the keystroke before.
func timedHits(key, previous rune, time float64, count int) []Stroke {
	return slices.Repeat([]Stroke{{Expected: key, Typed: key, Previous: previous, Time: time}}, count)
}

func learned(groups ...[]Stroke) KeyStats {
	s := NewKeyStats()
	s.Learn(slices.Concat(groups...))
	return s
}

// The rules, tips and weights against what KeyStats.swift returns for the same keystrokes.
func TestKeyStatsVectors(t *testing.T) {
	data, err := os.ReadFile(filepath.Join("..", "shared", "keystats.json"))
	if err != nil {
		t.Fatal(err)
	}
	type rate struct {
		Miss *float64
		Slow *float64
	}
	var cases []struct {
		Name   string
		Rounds []struct {
			Strokes []struct {
				Expected, Typed string
				Previous, Next  *string
				Time            *float64
				Count           int
			}
			WeakKeys, WeakPairs, SlowKeys, SlowPairs, Tips []string
			Progress                                       *string
			Keys                                           map[string]rate
			Fingers, Hands                                 []*float64
			Weights                                        map[string]float64
		}
	}
	if err := json.Unmarshal(data, &cases); err != nil {
		t.Fatal(err)
	}
	if len(cases) == 0 {
		t.Fatal("no cases")
	}
	char := func(s *string) rune {
		if s == nil {
			return 0
		}
		return []rune(*s)[0]
	}
	same := func(got float64, ok bool, want *float64) bool {
		return ok == (want != nil) && (!ok || near(got, *want))
	}
	for _, c := range cases {
		s := NewKeyStats()
		for i, round := range c.Rounds {
			before := s.tallies()
			var strokes []Stroke
			for _, g := range round.Strokes {
				k := Stroke{Expected: char(&g.Expected), Typed: char(&g.Typed), Previous: char(g.Previous), Next: char(g.Next)}
				if g.Time != nil {
					k.Time = *g.Time
				}
				strokes = append(strokes, slices.Repeat([]Stroke{k}, g.Count)...)
			}
			s.Learn(strokes)
			for _, l := range []struct {
				what      string
				got, want []string
			}{{"weak keys", s.WeakKeys(), round.WeakKeys}, {"weak pairs", s.WeakPairs(), round.WeakPairs},
				{"slow keys", s.SlowKeys(), round.SlowKeys}, {"slow pairs", s.SlowPairs(), round.SlowPairs}, {"tips", s.Tips(), round.Tips}} {
				if !slices.Equal(l.got, l.want) {
					t.Errorf("%s, round %d: %s %q, Swift %q", c.Name, i, l.what, l.got, l.want)
				}
			}
			want := ""
			if round.Progress != nil {
				want = *round.Progress
			}
			if got := s.Progress(&before); got != want {
				t.Errorf("%s, round %d: progress %q, Swift %q", c.Name, i, got, want)
			}
			for key, r := range round.Keys {
				miss, okMiss := s.MissRate(key)
				slow, okSlow := s.Slowness(key)
				if !same(miss, okMiss, r.Miss) || !same(slow, okSlow, r.Slow) {
					t.Errorf("%s, round %d: %q misses %v %v, slowness %v %v; Swift %v", c.Name, i, key, miss, okMiss, slow, okSlow, r)
				}
			}
			for finger, want := range round.Fingers {
				if got, ok := s.MissRateFinger(finger); !same(got, ok, want) {
					t.Errorf("%s, round %d: finger %d %v %v, Swift %v", c.Name, i, finger, got, ok, want)
				}
			}
			for hand, want := range round.Hands {
				if got, ok := s.MissRateHand(hand == 0); !same(got, ok, want) {
					t.Errorf("%s, round %d: hand %d %v %v, Swift %v", c.Name, i, hand, got, ok, want)
				}
			}
			weight := s.Weight()
			for text, want := range round.Weights {
				got := 1.0
				if weight != nil {
					got = weight(Quote{Text: text})
				}
				if !near(got, want) {
					t.Errorf("%s, round %d: %q weighs %v, Swift %v", c.Name, i, text, got, want)
				}
			}
		}
	}
}

func TestKeyStatsTips(t *testing.T) {
	s := learned(repeat('a', 'a', 0, 200), repeat('p', 'o', 0, 5), repeat('p', 'p', 0, 5))
	if _, ok := s.MissRate("p"); ok || len(s.Tips()) > 0 {
		t.Errorf("10 keystrokes on p are not enough: %v", s.Tips())
	}
	s.Learn(slices.Concat(repeat('p', 'o', 0, 10), repeat('p', 'p', 0, 10)))
	want := []string{"Fallas «P» el 50% de las veces: escribes «O», la tecla de al lado. La mano derecha se te va hacia la izquierda; recoloca los índices en F y J."}
	if got := s.Tips(); !slices.Equal(got, want) {
		t.Errorf("tips %q", got)
	}
	if w := s.Weight(); w(Quote{Text: "aaaa"}) != 1 || w(Quote{Text: "Papa"}) != 16 {
		t.Errorf("weights %v %v", w(Quote{Text: "aaaa"}), w(Quote{Text: "Papa"}))
	}
	// A key above the bar on average but too uneven to be sure is not slow.
	uneven := learned(timedHits('a', 0, 0.25, 200), timedHits('b', 0, 0.05, 10), timedHits('b', 0, 0.55, 10))
	if slow, ok := uneven.Slowness("b"); len(uneven.SlowKeys()) > 0 || !ok || slow <= 0 {
		t.Errorf("uneven %v %v", uneven.SlowKeys(), slow)
	}
	names := []string{"meñique izquierdo", "anular izquierdo", "corazón izquierdo", "índice izquierdo", "índice derecho", "corazón derecho", "anular derecho", "meñique derecho"}
	if !slices.Equal(FingerNames, names) {
		t.Errorf("fingers %q", FingerNames)
	}
}

func TestPickQuotesWeighted(t *testing.T) {
	four := []Quote{{Text: "aaaa"}, {Text: "bbbb"}, {Text: "cccc"}, {Text: "dddd"}}
	heavyB := func(q Quote) float64 {
		if q.Text == "bbbb" {
			return 1e12
		}
		return 1
	}
	if got := texts(PickQuotes(four, 3, 1<<30, heavyB)); !slices.Equal(got, []string{"bbbb"}) {
		t.Errorf("weighted pick %v", got)
	}
}

const pinnedStats = `{"keys":{"a":{"hits":200,"misses":0},"p":{"hits":15,"misses":15}},"pairs":{},"slips":{"p":{"o":15}}}`

// The names in stats.json are its format, shared with the Mac app: a file written with them by hand loads, and what the
// app writes has totals only.
func TestKeyStatsFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "stats.json")
	load := func(text string) KeyStats {
		if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
		s, err := LoadKeyStats(path)
		if err != nil {
			t.Fatal(err)
		}
		return s
	}
	if s := load(pinnedStats); !slices.Equal(s.WeakKeys(), []string{"p"}) || s.KeyTimes == nil || s.PairTimes == nil {
		t.Errorf("a file from before the timings: %+v", s)
	}
	for _, broken := range []string{"nope", "null", "{}", strings.Replace(pinnedStats, `"misses":15`, `"misses":-15`, 1),
		strings.Replace(pinnedStats, `"o":15`, `"o":-1`, 1), strings.Replace(pinnedStats, `"pairs":{}`, `"pairs":{},"keyTimes":{"p":{"count":2,"sum":-1,"squares":1}}`, 1)} {
		if s := load(broken); !reflect.DeepEqual(s, NewKeyStats()) {
			t.Errorf("broken stats %s gave %+v", broken, s)
		}
	}
	// Zero times and an empty pair, only in a hand-edited file, divide nothing by zero.
	zero := load(`{"keys":{},"pairs":{"":{"hits":0,"misses":30}},"slips":{},"keyTimes":{"e":{"count":20,"sum":0,"squares":0},"a":{"count":100,"sum":10,"squares":1}},"pairTimes":{"de":{"count":20,"sum":4,"squares":0.8}}}`)
	if got := zero.Tips(); len(got) != 1 || !strings.HasPrefix(got[0], "Dudas en «A»: tardas un 20% más") {
		t.Errorf("zero times: %q", got)
	}
	zero = load(`{"keys":{},"pairs":{},"slips":{},"keyTimes":{"a":{"count":20,"sum":0,"squares":0}}}`)
	if _, ok := zero.Slowness("a"); ok {
		t.Error("no overall time, no slowness")
	}

	twice := NewKeyStats()
	for range 2 {
		twice.Learn(timedHits('x', 'w', 0.3, 1))
	}
	if err := twice.Save(path); err != nil {
		t.Fatal(err)
	}
	var saved map[string]map[string]map[string]float64
	data, _ := os.ReadFile(path)
	if err := json.Unmarshal(data, &saved); err != nil {
		t.Fatal(err)
	}
	x := saved["keyTimes"]["x"]
	if len(saved) != 5 || len(x) != 3 || math.Abs(x["count"]-1.98) > 1e-9 || math.Abs(x["sum"]-0.594) > 1e-9 || math.Abs(x["squares"]-0.1782) > 1e-9 ||
		!reflect.DeepEqual(saved["pairTimes"]["wx"], x) {
		t.Errorf("saved %s", data)
	}
	if read, err := LoadKeyStats(path); err != nil || !reflect.DeepEqual(read, twice) {
		t.Errorf("read back %+v %v, saved %+v", read, err, twice)
	}
}

// A letter composed with a dead key takes two presses, so it has no time and is never slow; ñ has its own key.
func TestComposedLettersAreNotTimed(t *testing.T) {
	s := learned(timedHits('a', 0, 0.1, 100), timedHits('a', 0, 0.2, 100), timedHits('á', 't', 0.3, 40), timedHits('Ü', 0, 0.3, 40), timedHits('ñ', 0, 0.14, 40))
	if len(s.SlowKeys()) > 0 || len(s.SlowPairs()) > 0 || s.KeyTimes["ñ"].Count != 40 || s.Keys["á"].Hits != 40 {
		t.Errorf("slow %v %v, stats %+v", s.SlowKeys(), s.SlowPairs(), s)
	}
	// Times an earlier version saved go away with the next round that has the letter.
	s.KeyTimes["á"], s.PairTimes["tá"] = Timing{40, 12, 3.6}, Timing{40, 12, 3.6}
	s.Learn(timedHits('á', 't', 0.3, 1))
	if len(s.KeyTimes) != 2 || len(s.PairTimes) != 0 {
		t.Errorf("old times kept: %+v", s)
	}
}

// Each round reads stats.json again: a file copied in is learned from, and one that cannot be read is left alone.
func TestStatsReadAgain(t *testing.T) {
	s := newSession(t)
	finish := func() {
		s.practice("p")
		s.Type("p", t0)
	}
	finish()
	if err := os.WriteFile(s.statsPath, []byte(pinnedStats), 0o644); err != nil {
		t.Fatal(err)
	}
	finish()
	if got := s.Stats.Keys["a"].Hits; got != 200 {
		t.Errorf("a file copied in was lost: %+v", s.Stats)
	}
	// A folder in its place fails to read with an error other than "missing", as a locked file does.
	os.Remove(s.statsPath)
	if err := os.Mkdir(s.statsPath, 0o755); err != nil {
		t.Fatal(err)
	}
	finish()
	if info, err := os.Stat(s.statsPath); err != nil || !info.IsDir() || s.Stats.Keys["a"].Hits != 200 || s.Stats.Keys["p"].Hits < 15 {
		t.Errorf("an unreadable file was replaced or the stats dropped: %v %+v", err, s.Stats)
	}
}

// Session learns from each finished round, keeps the key stats next to the history and picks quotes with them.
func TestSessionCoach(t *testing.T) {
	dir := t.TempDir()
	open := func() *Session {
		return NewSession(NewHistory(filepath.Join(dir, "history.json")), filepath.Join(dir, "Colecciones"), LoadSettings(filepath.Join(dir, "settings.json")))
	}
	s := open()
	s.practice("abc")
	for _, text := range []string{"a", "ax", "a", "ab"} {
		s.Type(text, t0)
	}
	if !reflect.DeepEqual(s.Stats, NewKeyStats()) {
		t.Error("learned before the round ended")
	}
	s.Type("abc", t0.Add(time.Second))
	if len(s.Stats.Keys) != 3 || !reflect.DeepEqual(open().Stats, s.Stats) || s.Coach != (Advice{}) {
		t.Errorf("stats %+v, read back %+v, advice %v", s.Stats, open().Stats, s.Coach)
	}

	// The quote full of the weak key comes first in 31 of 32 rounds, not in half; each round holds one quote.
	os.WriteFile(filepath.Join(dir, "stats.json"), []byte(pinnedStats), 0o644)
	s = open()
	drills := []Quote{{Text: strings.Repeat("p", 150)}, {Text: strings.Repeat("a", 150)}}
	weakFirst := 0
	for range 40 {
		s.Choose(Collection{ID: "drill", Name: "Drill", ES: drills, EN: drills})
		if s.Round.Target[0] == 'p' {
			weakFirst++
		}
	}
	if weakFirst < 30 {
		t.Errorf("weak quote first in %d of 40 rounds", weakFirst)
	}

	// A round that leaves the key weak shows its tip; the one that takes it off the list says so, once.
	finish := func(text string) Advice {
		s.practice(text)
		if s.Coach != (Advice{}) {
			t.Errorf("advice %v before the round ends", s.Coach)
		}
		for n := range len(text) {
			s.Type(text[:n+1], t0.Add(time.Duration(n)*time.Second))
		}
		return s.Coach
	}
	if got := finish("pp"); got.Heading != "Consejo" || !strings.HasPrefix(got.Text, "Fallas «P» el 47% de las veces: escribes «O»") {
		t.Errorf("advice %v", got)
	}
	drill := strings.Repeat("p", 600)
	if got := finish(drill); got != (Advice{"Progreso", "«P» ya no es una tecla débil."}) {
		t.Errorf("advice %v", got)
	}
	if got := finish(drill); got.Heading == "Progreso" {
		t.Errorf("progress twice: %v", got)
	}
}
