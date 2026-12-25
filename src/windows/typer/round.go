package typer

import (
	"math"
	"slices"
	"strings"
	"time"
)

// Round is one attempt at a text: what was typed, every keystroke and the live score. Knows nothing of history or settings.
type Round struct {
	// Quotes make up Target, in order.
	Quotes []Quote
	Target []rune
	typed  []rune
	// Errors counts wrong keystrokes, including the ones corrected later.
	Errors     int
	keystrokes int
	// strokes is what Strokes returns; strokeAt is the target index of the last one, so a dead key composing there can
	// update it.
	strokes  []Stroke
	strokeAt int
	start    time.Time
	started  bool
	// lastKey is when the field's text last changed: a deletion is a keystroke too. Zero before the first keystroke.
	lastKey  time.Time
	finished bool
	// samples has one entry per change of the text: the speed curve, in memory only.
	samples []sample
}

// Stroke is a keystroke typed while everything before it was right: what the target expected, what came, the target
// characters around it (0 at either end of the text), and the seconds since the keystroke before it (0 for the first
// keystroke, after a pause, and for characters that arrived with the one before them).
type Stroke struct {
	Expected, Typed rune
	Previous, Next  rune
	Time            float64
}

// Pause is the gap between keystrokes, in seconds, over which it is a pause and not a slow key.
const Pause = 2.0

// sample is the seconds since the first keystroke and the correct characters after a change of the text.
type sample struct {
	seconds float64
	correct int
}

// Score is a round's speed and accuracy; Seconds is set only on the final score.
type Score struct {
	WPM, Accuracy, Seconds float64
}

func NewRound(quotes []Quote) Round {
	texts := make([]string, len(quotes))
	for i, q := range quotes {
		texts[i] = q.Text
	}
	return Round{Quotes: quotes, Target: []rune(strings.Join(texts, " ")), strokeAt: -1}
}

func (r *Round) Typed() []rune { return r.typed }

// Strokes is what KeyStats learns from. Keystrokes after an uncorrected error are left out: once the text is shifted,
// they say nothing about the keys.
func (r *Round) Strokes() []Stroke { return r.strokes }

// Type takes the field's whole text. Returns the final score on the keystroke that completes the round, false on
// every other one; once complete, typing is ignored.
func (r *Round) Type(text string, now time.Time) (Score, bool) {
	if r.finished {
		return Score{}, false
	}
	goal := r.Target
	next := []rune(text)
	next = next[:min(len(next), len(goal))]
	old := r.typed
	if !r.started && len(next) > 0 {
		r.start, r.started = now, true
	}
	changed := !slices.Equal(next, old)
	gap := 0.0
	if !r.lastKey.IsZero() {
		// A zero gap is not a keystroke time, and a clock set back gives a negative one.
		if gap = now.Sub(r.lastKey).Seconds(); gap < 0 || gap > Pause {
			gap = 0
		}
	}
	if changed {
		r.lastKey = now
	}
	if len(next) > len(old) {
		clean := 0
		for clean < len(next) && next[clean] == goal[clean] {
			clean++
		}
		for i := len(old); i < len(next); i++ {
			r.keystrokes++
			if next[i] != goal[i] {
				r.Errors++
			}
			if i > clean {
				continue
			}
			s := Stroke{Expected: goal[i], Typed: next[i]}
			if i > 0 {
				s.Previous = goal[i-1]
			}
			if i+1 < len(goal) {
				s.Next = goal[i+1]
			}
			if i == len(old) {
				s.Time = gap
			}
			r.strokes = append(r.strokes, s)
			r.strokeAt = i
		}
	} else if i := len(next) - 1; len(next) == len(old) && i >= 0 && next[i] != old[i] {
		// A dead key composed in place (´ then á): re-score that keystroke.
		if old[i] != goal[i] {
			r.Errors--
		}
		if next[i] != goal[i] {
			r.Errors++
		}
		if r.strokeAt == i {
			r.strokes[len(r.strokes)-1].Typed = next[i]
		}
	}
	r.typed = next
	if changed && r.started {
		r.samples = append(r.samples, sample{now.Sub(r.start).Seconds(), r.Correct()})
	}
	pendingAccent := len(next) > 0 && strings.ContainsRune("´¨`^~ˆ˜", next[len(next)-1]) && next[len(next)-1] != goal[len(goal)-1]
	if len(next) != len(goal) || pendingAccent || !r.started {
		return Score{}, false
	}
	s, _ := r.Live(now)
	r.finished = true
	s.Seconds = now.Sub(r.start).Seconds()
	return s, true
}

// Live is the score so far; false until the first keystroke. WPM counts only correct characters; accuracy counts
// every keystroke, including corrected mistakes.
func (r *Round) Live(now time.Time) (Score, bool) {
	if !r.started {
		return Score{}, false
	}
	seconds := now.Sub(r.start).Seconds()
	s := Score{Accuracy: 1}
	if seconds > 0 {
		s.WPM = float64(r.Correct()) / 5 / (seconds / 60)
	}
	if r.keystrokes > 0 {
		s.Accuracy = float64(r.keystrokes-r.Errors) / float64(r.keystrokes)
	}
	return s, true
}

// Elapsed is the seconds since the first keystroke; false before it.
func (r *Round) Elapsed(now time.Time) (float64, bool) {
	return now.Sub(r.start).Seconds(), r.started
}

// Speeds is the WPM in equal windows of about 2 s from the first keystroke to the last change; empty before any time
// passed.
func (r *Round) Speeds() []float64 {
	if len(r.samples) == 0 {
		return nil
	}
	last := r.samples[len(r.samples)-1]
	if last.seconds <= 0 {
		return nil
	}
	n := max(1, int(math.Round(last.seconds/2)))
	speeds := make([]float64, n)
	next, correct := 0, 0 // the first sample past the time read last, and the correct characters at that time
	correctAt := func(seconds float64) int {
		for next < len(r.samples) && r.samples[next].seconds <= seconds {
			correct = r.samples[next].correct
			next++
		}
		return correct
	}
	before := correctAt(0)
	for i := range speeds {
		correct := last.correct // the last edge is the last sample itself, so rounding never drops it
		if i < n-1 {
			correct = correctAt(last.seconds * float64(i+1) / float64(n))
		}
		speeds[i] = max(0, float64(correct-before)/5/(last.seconds/float64(n)/60))
		before = correct
	}
	return speeds
}

// Consistency is 1 − the speeds' standard deviation / their mean, in 0...1; false with fewer than 2 windows or no speed.
func (r *Round) Consistency() (float64, bool) {
	speeds := r.Speeds()
	mean := Mean(speeds)
	if len(speeds) < 2 || mean <= 0 {
		return 0, false
	}
	variance := 0.0
	for _, s := range speeds {
		variance += (s - mean) * (s - mean)
	}
	return min(1, max(0, 1-math.Sqrt(variance/float64(len(speeds)))/mean)), true
}

// Mean of values; 0 when there are none.
func Mean(values []float64) float64 {
	if len(values) == 0 {
		return 0
	}
	sum := 0.0
	for _, v := range values {
		sum += v
	}
	return sum / float64(len(values))
}

// Correct counts typed characters that match the target at the same position.
func (r *Round) Correct() int {
	n := 0
	for i, c := range r.typed {
		if c == r.Target[i] {
			n++
		}
	}
	return n
}

// Source of the quote under the cursor; false for unattributed quotes.
func (r *Round) Source() (string, bool) {
	end := 0
	for _, q := range r.Quotes {
		end += runeCount(q.Text) + 1
		if len(r.typed) < end {
			return deref(q.Source)
		}
	}
	if len(r.Quotes) > 0 {
		return deref(r.Quotes[len(r.Quotes)-1].Source)
	}
	return "", false
}

func deref(s *string) (string, bool) {
	if s == nil {
		return "", false
	}
	return *s, true
}
