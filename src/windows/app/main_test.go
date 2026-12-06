//go:build windows

package main

import (
	"testing"
	"time"
	_ "time/tzdata" // Windows has no zoneinfo for LoadLocation
)

func TestNextMidnight(t *testing.T) {
	for _, c := range []struct {
		zone string
		now  time.Time // wall clock in zone
		want string    // local time of the deadline
	}{
		{"Europe/Madrid", time.Date(2026, 12, 6, 15, 0, 0, 0, time.UTC), "2026-12-07 00:00:01"},
		// Clocks jump from 00:00 to 01:00 on 6 September 2026: midnight does not exist.
		{"America/Santiago", time.Date(2026, 9, 5, 23, 30, 0, 0, time.UTC), "2026-09-06 01:00:01"},
	} {
		loc, err := time.LoadLocation(c.zone)
		if err != nil {
			t.Fatal(err)
		}
		n := c.now
		now := time.Date(n.Year(), n.Month(), n.Day(), n.Hour(), n.Minute(), 0, 0, loc)
		got := nextMidnight(now)
		if !got.After(now) || got.Format("2006-01-02 15:04:05") != c.want {
			t.Errorf("%s: nextMidnight(%v) = %v, want %s, after now", c.zone, now, got, c.want)
		}
	}
}
