//go:build windows

package main

import (
	"fmt"
	"math"
	"time"
	"unsafe"

	"aibertyper/typer"
)

// historyPage is the state of the Historial tab. What it shows is computed from the rounds once per visit, not on every
// frame: hovering a day redraws the window, and a long history takes milliseconds to go through.
type historyPage struct {
	pinned int // clicked day of the calendar, as an index into days; -1 for none
	bar    int // clicked bar, as an index into the last 20 rounds; -1 for the latest

	ready        bool
	rounds       int
	today        time.Time
	streak, best int
	accuracy     float64
	records      [2]string
	days         []typer.ActivityDay
	achievements []typer.EarnedAchievement
}

func newHistoryPage() historyPage { return historyPage{pinned: -1, bar: -1} }

func (p *historyPage) reset() { p.ready = false }

const (
	calendarCell  = 16
	calendarStep  = 20
	calendarInset = 24 // weekday initials and the gap after them
	calendarWeeks = (settingsWidth - 2*settingsPad - calendarInset + calendarStep - calendarCell) / calendarStep
)

func (p *historyPage) load(s *typer.Session) {
	rounds, t := s.Rounds(), now()
	y, m, d := t.Date()
	today := time.Date(y, m, d, 0, 0, 0, 0, time.Local)
	if p.ready && p.rounds == len(rounds) && p.today.Equal(today) {
		return
	}
	if p.rounds != len(rounds) || !p.today.Equal(today) {
		p.pinned, p.bar = -1, -1 // the indices moved
	}
	p.ready, p.rounds, p.today = true, len(rounds), today
	p.streak, p.best = s.Streak(t), s.BestStreak()
	p.days = typer.ActivityDays(rounds, time.Local, t, calendarWeeks, firstWeekday())
	p.achievements = s.Achievements()
	p.accuracy = 0
	for _, r := range rounds {
		p.accuracy += r.Accuracy / float64(len(rounds))
	}
	for i, lang := range []typer.Lang{typer.ES, typer.EN} {
		p.records[i] = ""
		if wpm, ok := typer.Record(rounds, lang); ok {
			p.records[i] = whole(wpm)
		}
	}
}

// firstWeekday is the first day of the week in the user's Windows settings.
func firstWeekday() time.Weekday {
	var day uint32
	const firstDayOfWeek, asNumber = 0x100C, 0x20000000
	if r, _, _ := pGetLocaleInfoEx.Call(0, firstDayOfWeek|asNumber, uintptr(unsafe.Pointer(&day)), 2); r == 0 {
		return time.Monday
	}
	return time.Weekday((day + 1) % 7) // Windows counts from Monday
}

var (
	months      = []string{"enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"}
	shortMonths = []string{"ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"}
	weekdays    = []string{"domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"}
	initials    = []string{"D", "L", "M", "X", "J", "V", "S"}
)

func shortDate(t time.Time) string { return fmt.Sprintf("%d %s", t.Day(), shortMonths[t.Month()-1]) }

// when is "Hoy, 22:41", "Ayer, 19:05" or "3 oct, 18:20", in t's zone.
func when(t, now time.Time) string {
	clock := t.Format("15:04")
	sameDay := func(o time.Time) bool { return t.Year() == o.Year() && t.YearDay() == o.YearDay() }
	switch {
	case sameDay(now):
		return "Hoy, " + clock
	case sameDay(time.Date(now.Year(), now.Month(), now.Day()-1, 12, 0, 0, 0, now.Location())):
		return "Ayer, " + clock
	}
	return shortDate(t) + ", " + clock
}

func plural(n int, one, many string) string {
	if n == 1 {
		return "1 " + one
	}
	return fmt.Sprint(n, " ", many)
}

func whole(x float64) string { return fmt.Sprint(int(math.Round(x))) }

// percent of a fraction: 0.973 is "97%".
func percent(x float64) string { return whole(x*100) + "%" }

// signed is x with its sign, "+3" or "−2".
func signed(x float64) string {
	if n := int(math.Round(x)); n < 0 {
		return fmt.Sprint("−", -n)
	}
	return "+" + whole(x)
}

// stats draws big numbers over their captions in a row; returns its height.
func (v *view) stats(x, y float32, col color, items ...[2]string) float32 {
	h := float32(0)
	for _, item := range items {
		w, ih := v.cell(item[0], item[1], 26, col, x, y)
		x, h = x+w+34, ih
	}
	return h
}

func (w *settingsWindow) drawHistory(v *view, x, y, width float32) float32 {
	p, s := &w.history, w.app.session
	rounds := s.Rounds()
	top := y
	y += 22
	if len(rounds) == 0 {
		f := ui(13, regular)
		v.text("Todavía no hay rondas. Pulsa "+w.app.hotKey.Label()+" para practicar.", f, x, y, muted())
		return y + f.height - top
	}
	p.load(s)
	y += v.stats(x, y, gFg, [2]string{fmt.Sprint(p.streak), "racha actual"}, [2]string{fmt.Sprint(p.best), "mejor racha"}) + 14
	calendarY := y
	y += w.calendar(v, x, y)

	y += v.section("Logros", x, y)
	nf, rf := ui(13, medium), ui(12, regular)
	for i, a := range p.achievements {
		cx, col, detail := x+float32(i%2)*(width/2+12), gFg, ""
		if a.Date.IsZero() {
			col, detail = muted(), a.Rule
		} else {
			d := a.Date.Local()
			detail = fmt.Sprintf("%s %d", shortDate(d), d.Year())
		}
		// A medal: filled once earned.
		if a.Date.IsZero() {
			v.strokeRound(cx, y+nf.height/2-4, 8, 8, 4, 1, muted().times(0.6))
		} else {
			v.fillRound(cx, y+nf.height/2-4, 8, 8, 4, gYellow)
		}
		v.text(a.Name, nf, cx+18, y, col)
		v.text(detail, rf, cx+18, y+nf.height+2, muted())
		if i%2 == 1 || i == len(p.achievements)-1 {
			y += nf.height + 2 + rf.height + 12
		}
	}
	y -= 8

	y += v.section("Velocidad", x, y)
	recent := s.RecentWPMs()
	average := 0.0
	for _, wpm := range recent {
		average += wpm / float64(len(recent))
	}
	items := [][2]string{{whole(average), fmt.Sprint("media últimas ", len(recent))}}
	for i, lang := range []typer.Lang{typer.ES, typer.EN} {
		if p.records[i] != "" {
			items = append(items, [2]string{p.records[i], "récord " + lang.Label()})
		}
	}
	caption := "rondas"
	if len(rounds) == 1 {
		caption = "ronda"
	}
	items = append(items, [2]string{percent(p.accuracy), "precisión media"}, [2]string{fmt.Sprint(len(rounds)), caption})
	y += v.stats(x, y, gPink, items...)
	if len(recent) > 1 {
		y = w.bars(v, recent, x, y+20, width)
		y = w.roundDetail(v, rounds[len(rounds)-len(recent):], average, x, y+14, width)
	}

	y += 14
	for i := len(rounds) - 1; i >= max(0, len(rounds)-3); i-- {
		r := rounds[i]
		f, mf := ui(13, regular), mono(13, true)
		v.text(when(r.Date.Local(), now()), f, x, y+7, muted())
		v.text(r.Lang.Label(), f, x+120, y+7, gFg)
		wpm, accuracy := whole(r.WPM)+" ppm", percent(r.Accuracy)
		my := y + 7 + (f.height-mf.height)/2
		v.text(wpm, mf, x+width-60-v.width(wpm, mf), my, gFg)
		v.text(accuracy, mf, x+width-v.width(accuracy, mf), my, gFg)
		y += f.height + 14
		v.rule(x, y, width)
		y++
	}
	w.dayLabel(v, x, calendarY) // over everything around the calendar
	return y - top
}

// dayTint is the fill opacity of a day with rounds: 1–2, 3–5, 6 or more. 0.8 at most, like the Análisis keycaps.
func dayTint(rounds int) float64 {
	switch {
	case rounds <= 2:
		return 0.3
	case rounds <= 5:
		return 0.55
	}
	return 0.8
}

func dayColor(rounds int) color {
	if rounds == 0 {
		return border()
	}
	return gNeon.times(dayTint(rounds))
}

// calendar is the activity calendar: one column per week, oldest left, cut at today; returns its height.
func (w *settingsWindow) calendar(v *view, x, y float32) float32 {
	p := &w.history
	f := ui(11, regular)
	for i, d := range p.days {
		if d.Date.Day() == 1 {
			v.text(shortMonths[d.Date.Month()-1], f, x+calendarInset+float32(i/7)*calendarStep, y, muted())
		}
	}
	gy := y + 18
	for row := 0; row < 6; row += 2 {
		v.text(initials[p.days[row].Date.Weekday()], f, x, gy+float32(row)*calendarStep+(calendarCell-f.height)/2, muted())
	}
	for i, d := range p.days {
		cx, cy := x+calendarInset+float32(i/7)*calendarStep, gy+float32(i%7)*calendarStep
		// The gap after a cell counts as part of it, so the pointer never falls between two days.
		v.button(fmt.Sprint("day", i), cx, cy, calendarStep, calendarStep, func() {
			if p.pinned == i {
				p.pinned = -1
			} else {
				p.pinned = i
			}
		})
		v.hits[len(v.hits)-1].pointerOnly = true
		v.fillRound(cx, cy, calendarCell, calendarCell, 3, dayColor(d.Rounds))
		// Today in the text color, the pinned day in pink.
		if i == p.pinned {
			v.strokeRound(cx-2.5, cy-2.5, calendarCell+5, calendarCell+5, 5, 1.5, gPink)
		} else if i == len(p.days)-1 {
			v.strokeRound(cx-2.5, cy-2.5, calendarCell+5, calendarCell+5, 5, 1.5, gFg)
		}
	}
	ly := gy + 7*calendarStep - 4 + 10
	lx := x + calendarInset
	for _, l := range []struct {
		rounds int
		label  string
	}{{0, "0"}, {1, "1–2"}, {3, "3–5"}, {6, "6+ rondas"}} {
		v.fillRound(lx, ly+(f.height-12)/2, 12, 12, 3, dayColor(l.rounds))
		v.text(l.label, f, lx+18, ly, muted())
		lx += 18 + v.width(l.label, f) + 14
	}
	return ly + f.height - y
}

// dayLabel says the date and the rounds of the pinned day, or of the one under the pointer.
func (w *settingsWindow) dayLabel(v *view, x, y float32) {
	p := &w.history
	i := p.pinned
	if i < 0 {
		if n, _ := fmt.Sscanf(v.hover, "day%d", &i); n == 0 {
			return
		}
	}
	if i < 0 || i >= len(p.days) {
		return
	}
	d := p.days[i]
	text := fmt.Sprintf("%s, %d de %s: %s", weekdays[d.Date.Weekday()], d.Date.Day(), months[d.Date.Month()-1], plural(d.Rounds, "ronda", "rondas"))
	f := ui(12, semibold)
	lw, lh := v.width(text, f)+16, f.height+8
	// From the cell to the right in the left half, to the left in the right half: it never leaves the window.
	lx := x + calendarInset + float32(i/7)*calendarStep
	if i/7 >= calendarWeeks/2 {
		lx += calendarCell - lw
	}
	ly := y + 18 + float32(i%7)*calendarStep - 5 - lh
	v.fillRound(lx, ly, lw, lh, 6, gFg)
	v.text(text, f, lx+8, ly+4, gBg)
}

// selectedBar is the bar shown in the detail below: the clicked one, or the latest.
func (p *historyPage) selectedBar(n int) int {
	if p.bar >= 0 && p.bar < n {
		return p.bar
	}
	return n - 1
}

// bars is one bar per recent round, oldest first; a click selects its round. Returns the y under it.
func (w *settingsWindow) bars(v *view, wpms []float64, x, y, width float32) float32 {
	const height, gap = 90, 5
	bw := min(22, (width+gap)/float32(len(wpms))-gap)
	x += (width - float32(len(wpms))*(bw+gap) + gap) / 2
	selected := w.history.selectedBar(len(wpms))
	top, low := wpms[0], wpms[0]
	for _, wpm := range wpms {
		top, low = max(top, wpm), min(low, wpm)
	}
	low *= 0.7
	for i, wpm := range wpms {
		h := float32(height)
		if top > low {
			h = 6 + (height-6)*float32((wpm-low)/(top-low))
		}
		bx, by := x+float32(i)*(bw+gap), y+height-h
		// The whole column is clickable, not only the bar.
		hovered := v.button(fmt.Sprint("bar", i), bx, y, bw, height, func() { w.history.bar = i })
		switch {
		case i == selected:
			if !v.dry {
				b := linear(pointF{0, v.oy + by - 1}, pointF{0, v.oy + by + h + 1}, gPink, gNeon)
				v.c.fillRoundBrush(v.ox+bx, v.oy+by, bw, h, 3, b)
				deleteBrush(b)
			}
		case hovered:
			v.fillRound(bx, by, bw, h, 3, gPink.times(0.65))
		default:
			v.fillRound(bx, by, bw, h, 3, gPink.times(0.3))
		}
	}
	v.rule(settingsPad, y+height, settingsWidth-2*settingsPad)
	return y + height + 1
}

// roundDetail is a card with the numbers of the selected round. Returns the y under it.
func (w *settingsWindow) roundDetail(v *view, rounds []typer.RoundResult, average float64, x, y, width float32) float32 {
	selected := w.history.selectedBar(len(rounds))
	r := rounds[selected]
	f, sf := ui(12, regular), ui(12, semibold)
	valueH := mono(26, true).height + 2 + f.height
	h := 14 + sf.height + 10 + valueH + 14
	v.strokeRound(x, y, width, h, 10, 1, border())
	title := when(r.Date.Local(), now()) + " · " + r.Lang.Label()
	v.text(title, sf, x+14, y+14, gFg)
	if selected == len(rounds)-1 {
		v.text("última ronda", f, x+14+v.width(title, sf)+8, y+14, muted())
	}
	const hint = "Haz clic en una barra para ver esa ronda"
	v.text(hint, f, x+width-14-v.width(hint, f), y+14, muted())
	v.stats(x+14, y+14+sf.height+10, gPink, [2]string{whole(r.WPM), "ppm"}, [2]string{percent(r.Accuracy), "precisión"},
		[2]string{whole(r.Seconds) + "s", "tiempo"}, [2]string{signed(r.WPM - average), "sobre tu media"})
	return y + h
}
