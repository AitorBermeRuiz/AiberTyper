package typer

import "time"

// ActivityDay is one cell of the activity calendar: the midnight starting the day and its rounds.
type ActivityDay struct {
	Date   time.Time
	Rounds int
}

// ActivityDays lists the days of the last weeks calendar weeks, oldest first, from a first day of the week up to
// today, so day i sits in column i / 7 and row i % 7. Stepped by the calendar, so a daylight-saving day keeps its place.
func ActivityDays(rounds []RoundResult, loc *time.Location, now time.Time, weeks int, first time.Weekday) []ActivityDay {
	perDay := RoundsPerDay(rounds, loc)
	sinceFirst := (int(now.In(loc).Weekday()) - int(first) + 7) % 7
	days := make([]ActivityDay, 0, weeks*7)
	for offset := -(weeks-1)*7 - sinceFirst; offset <= 0; offset++ {
		d := day(now, loc, offset)
		days = append(days, ActivityDay{d, perDay[d]})
	}
	return days
}
