//go:build windows

package main

import (
	"math"
	"testing"
	"time"
)

func TestWhen(t *testing.T) {
	now := time.Date(2026, 1, 1, 0, 30, 0, 0, time.UTC)
	for _, c := range []struct {
		t    time.Time
		want string
	}{
		{time.Date(2026, 1, 1, 0, 5, 0, 0, time.UTC), "Hoy, 00:05"},
		{time.Date(2025, 12, 31, 19, 5, 0, 0, time.UTC), "Ayer, 19:05"}, // across the year
		{time.Date(2025, 12, 30, 23, 59, 0, 0, time.UTC), "30 dic, 23:59"},
		{time.Date(2025, 1, 1, 9, 0, 0, 0, time.UTC), "1 ene, 09:00"}, // the same day of another year
	} {
		if got := when(c.t, now); got != c.want {
			t.Errorf("when(%v) = %q, want %q", c.t, got, c.want)
		}
	}
}

func TestSigned(t *testing.T) {
	for x, want := range map[float64]string{3.4: "+3", -2.6: "−3", 0.2: "+0", -0.2: "+0"} {
		if got := signed(x); got != want {
			t.Errorf("signed(%v) = %q, want %q", x, got, want)
		}
	}
}

func TestPlaceTip(t *testing.T) {
	const n = 4
	// At rest, whatever the way there: card (to + k) is k steps behind the front one, which alone shows its tip.
	for _, backward := range []bool{false, true} {
		for to := range n {
			from := (to + n - 1) % n
			if backward {
				from = (to + 1) % n
			}
			for k := range n {
				c := placeTip((to+k)%n, n, from, to, backward, 1)
				if math.Abs(c.offset-float64(k*tipStep)) > 1e-9 || math.Abs(c.scaleX-(1-float64(k)*0.05)) > 1e-9 || math.Abs(c.scaleY-c.scaleX) > 1e-9 {
					t.Errorf("backward %v to %d: card %d at rest is %+v", backward, to, k, c)
				}
				if (k == 0) != (c.text > 0.999) || (k != 0) != (c.text == 0) {
					t.Errorf("backward %v to %d: card %d shows its tip at %v", backward, to, k, c.text)
				}
			}
		}
	}
	// The turning card starts above the others and ends under them going forward, and the reverse going back.
	for _, c := range []struct {
		backward  bool
		card      int
		phase     float64
		wantAbove bool
	}{{false, 0, 0.1, true}, {false, 0, 0.9, false}, {true, 3, 0.1, false}, {true, 3, 0.9, true}} {
		to := 1
		if c.backward {
			to = 3
		}
		turning := placeTip(c.card, n, 0, to, c.backward, c.phase).order
		for i := range n {
			if o := placeTip(i, n, 0, to, c.backward, c.phase).order; i != c.card && (turning > o) != c.wantAbove {
				t.Errorf("backward %v at %v: the turning card's order is %v and card %d's %v", c.backward, c.phase, turning, i, o)
			}
		}
	}
}

func TestColorRef(t *testing.T) {
	if got := colorRef(opaque | 0x1B1113); got != 0x13111B {
		t.Errorf("colorRef = %#x", got)
	}
}

// A dialog opened from the panel leaves the settings window usable: its buttons must not start a second flow.
func TestOneDialogFlowAtATime(t *testing.T) {
	a := &app{inDialog: true, dialogOwner: 7}
	a.importCollections()
	a.changeHotKey()
	if !a.inDialog || a.dialogOwner != 7 {
		t.Errorf("the open flow changed: inDialog %v, dialogOwner %v", a.inDialog, a.dialogOwner)
	}
}
