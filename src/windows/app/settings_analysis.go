//go:build windows

package main

import (
	"fmt"
	"math"
	"slices"
	"strings"
	"time"

	"aibertyper/typer"
)

// analysisPage is the state of the Análisis tab: which measure tints the keys, and the front card of the tip deck with
// the turn that brought it there.
type analysisPage struct {
	speed    bool
	tip      int
	from     int
	backward bool
	turnAt   time.Time // zero: no turn, the deck is still
}

const (
	tipTurn = 560 * time.Millisecond
	tipStep = 8 // how much of each card behind shows under the one before
)

// heat is how strong a miss rate in percent looks, from 0 to 1: full at 20 %.
func heat(percent int) float64 { return min(max(float64(percent)/20, 0), 1) }

func (w *settingsWindow) drawAnalysis(v *view, x, y, width float32) float32 {
	p, stats := &w.analysis, &w.app.session.Stats
	top := y
	selected := 0
	if p.speed {
		selected = 1
	}
	h := v.section("Teclas", x, y)
	v.choice("measure-", []string{"Fallos", "Velocidad"}, selected, x+width, y+h-18, func(i int) { p.speed = i == 1 })
	y += h
	for row, letters := range typer.KeyRows {
		kx := x + []float32{0, 13, 39}[row] // a quarter and three quarters of a key, like a keyboard
		for _, r := range letters {
			w.heatKey(v, string(r), kx, y)
			kx += 52
		}
		y += 48
	}
	y -= 6

	y += v.section("Dedos", x, y)
	nf, f := mono(10, false), ui(11, regular)
	for i, name := range typer.FingerNames {
		fx := x + float32(i)*52
		if i >= 4 {
			fx += 46 // the gap between the hands
		}
		if rate, ok := stats.MissRateFinger(i); ok {
			n := int(math.Round(rate * 100))
			label := fmt.Sprint(n, "%")
			v.text(label, nf, fx+(46-v.width(label, nf))/2, y, gFg)
			if fill := 24 * float32(heat(n)); fill > 0 {
				v.fillRound(fx, y+nf.height+4+24-fill, 46, fill, 4, gNeon.times(0.8*heat(n)))
			}
		}
		v.strokeRound(fx, y+nf.height+4, 46, 24, 4, 1, border())
		finger, _, _ := strings.Cut(name, " ")
		finger = strings.ToUpper(string([]rune(finger)[:1])) + string([]rune(finger)[1:])
		v.text(finger, f, fx+(46-v.width(finger, f))/2, y+nf.height+4+24+4, muted())
	}
	y += nf.height + 4 + 24 + 4 + f.height + 8
	hand := func(left bool) string {
		if rate, ok := stats.MissRateHand(left); ok {
			return percent(rate)
		}
		return "sin datos"
	}
	hf := ui(12, regular)
	v.text("Mano izquierda "+hand(true)+" · Mano derecha "+hand(false), hf, x, y, muted())
	y += hf.height

	tips := stats.Tips()
	tips = tips[:min(4, len(tips))]
	h = v.section("Consejos", x, y)
	if len(tips) == 0 {
		y += h
		y += v.paragraph("Todavía no hay suficientes datos. Los consejos aparecen cuando una tecla falla o tarda más que el resto.",
			ui(13, regular), x, y, width, muted())
		return y - top
	}
	p.tip = min(p.tip, len(tips)-1)
	if len(tips) > 1 {
		cy := y + h - 18
		turn := func(step int) func() {
			return func() {
				p.from, p.tip, p.backward = p.tip, (p.tip+step+len(tips))%len(tips), step < 0
				p.turnAt = time.Time{}
				if w.app.motion() {
					p.turnAt = now()
				}
			}
		}
		cf := mono(12, false)
		count := fmt.Sprintf("%d / %d", p.tip+1, len(tips))
		right := x + width
		w.tipArrow(v, "tip-next", 1, right-28, cy, turn(1))
		v.text(count, cf, right-28-8-v.width(count, cf), cy-cf.height/2, muted())
		w.tipArrow(v, "tip-back", -1, right-28-8-v.width(count, cf)-8-28, cy, turn(-1))
	}
	y += h
	return y + w.tipDeck(v, tips, x, y, width) - top
}

// heatKey is one key of the heat map: the more it fails the stronger the fill, full at 20 % of misses. By speed, the
// slower than the mean the stronger, full at 50 % slower and empty when faster.
func (w *settingsWindow) heatKey(v *view, key string, x, y float32) {
	stats := &w.app.session.Stats
	rate, ok := stats.MissRate(key)
	n := int(math.Round(rate * 100))
	strength, label := heat(n), fmt.Sprint(n, "%")
	if w.analysis.speed {
		rate, ok = stats.Slowness(key)
		n = int(math.Round(rate * 100))
		strength, label = min(max(float64(n)/50, 0), 1), signed(rate*100)+"%"
		if n == 0 {
			label = "0%"
		}
	}
	kf, lf := mono(14, true), mono(10, false)
	name := strings.ToUpper(key)
	nx := x + (46-v.width(name, kf))/2
	if !ok {
		v.strokeRound(x, y, 46, 42, 6, 1, border())
		v.text(name, kf, nx, y+(42-kf.height)/2, muted())
		return
	}
	// 0.8 at most: the text on solid neon falls under 4.5:1 contrast.
	v.fillRound(x, y, 46, 42, 6, gNeon.times(0.8*strength))
	v.strokeRound(x, y, 46, 42, 6, 1, border())
	ty := y + (42-kf.height-lf.height)/2
	v.text(name, kf, nx, ty, gFg)
	v.text(label, lf, x+(46-v.width(label, lf))/2, ty+kf.height, gFg)
}

func (w *settingsWindow) tipArrow(v *view, id string, dir, x, cy float32, action func()) {
	line := border()
	if v.button(id, x, cy-12, 28, 24, action) {
		v.fillRound(x, cy-12, 28, 24, 12, gPink.times(0.18))
		line = gPink
	}
	v.strokeRound(x, cy-12, 28, 24, 12, 1, line)
	if !v.dry {
		iconChevron(v.c, v.ox+x+14, v.oy+cy, dir, gPink)
	}
}

const tipTextInset = 14 + 34 + 12

// tipDeck is a stack of cards with one tip each. An arrow turns the front card over to the back of the stack, or brings
// the last one to the front (SettingsView.tipStack has the same motion). Returns its height.
func (w *settingsWindow) tipDeck(v *view, tips []string, x, y, width float32) float32 {
	p := &w.analysis
	f := ui(13, regular)
	cardH := float32(64) // as tall as the longest tip needs
	for _, tip := range tips {
		cardH = max(cardH, float32(len(v.wrap(tip, f, width-tipTextInset-14)))*f.height+22)
	}
	n := len(tips)
	phase := 1.0
	if !p.turnAt.IsZero() {
		phase = min(float64(now().Sub(p.turnAt))/float64(tipTurn), 1)
		w.animate(p.turnAt, tipTurn)
	}
	if phase >= 1 || p.from >= n {
		phase, p.turnAt, p.from = 1, time.Time{}, p.tip
	}
	cards := make([]tipCard, n)
	for i := range tips {
		cards[i] = placeTip(i, n, p.from, p.tip, p.backward, phase)
	}
	slices.SortStableFunc(cards, func(a, b tipCard) int {
		if a.order < b.order {
			return -1
		}
		return 1
	})
	for _, c := range cards {
		cx, cy := v.ox+x+width/2, v.oy+y+cardH/2+float32(c.offset)
		v.c.stretched(cx, cy, float32(c.scaleX), float32(c.scaleY), func() {
			w.tipCard(v, tips[c.index], c, x, y+float32(c.offset), width, cardH)
		})
	}
	return cardH + float32(n-1)*tipStep
}

// tipCard is where one card of the deck is at a moment of a turn.
type tipCard struct {
	index          int
	order          float64 // painted from the lowest to the highest
	scaleX, scaleY float64
	offset         float64
	light          float64 // of its border and glow
	text           float64 // opacity of the tip on it
}

// placeTip places card i of n at phase (0 to 1) of the turn from the front card from to the front card to.
func placeTip(i, n, from, to int, backward bool, phase float64) tipCard {
	start, end := (i-from+n)%n, (i-to+n)%n
	ease := phase * phase * (3 - 2*phase)
	fold := phase
	turning := from != to && start == 0
	if backward {
		fold, turning = 1-phase, from != to && end == 0
	}
	depth := float64(start) + float64(end-start)*ease
	lift, rise := 0.0, 0.0
	if turning && fold > 0 && fold < 1 {
		lift = math.Sin(math.Pi * fold)
	}
	if !turning && end == 0 && phase < 1 {
		rise = 8 * math.Sin(math.Pi*phase)
	}
	oldFace, newFace := 0.0, 0.0
	if start == 0 {
		oldFace = max(0, 1-phase/0.24)
	}
	if end == 0 {
		newFace = max(0, (phase-0.55)/0.45)
	}
	order := -depth
	if turning {
		// The turning card changes sides of the stack while it is lifted and almost edge-on.
		if fold < 0.53 {
			order = 1
		} else {
			order = -float64(n)
		}
	}
	scale := 1 - depth*0.05 + lift*0.06
	return tipCard{
		index: i, order: order, scaleX: scale, scaleY: scale * math.Cos(lift*67*math.Pi/180),
		offset: depth*tipStep - lift*34 - rise,
		light:  max(0.24, 1-depth*0.26) + lift*0.2,
		text:   max(oldFace, newFace),
	}
}

func (w *settingsWindow) tipCard(v *view, tip string, card tipCard, x, y, width, h float32) {
	const radius = 13
	// The neon glow under the card, fading out.
	for i := float32(9); i >= 1; i -= 2 {
		v.fillRound(x-i, y-i+3, width+2*i, h+2*i, radius+i, gNeon.times(0.05*card.light*card.light))
	}
	v.fillRound(x, y, width, h, radius, gBg)
	ox, oy := v.ox+x, v.oy+y
	glow := radial(ox-300, oy-300, 600, 600, gNeon.times(0.25*card.light))
	v.c.fillRoundBrush(ox, oy, width, h, radius, glow)
	deleteBrush(glow)
	line := linear(pointF{ox, oy}, pointF{ox + width, oy + h}, gPink, gNeon)
	blend3(line, gPink.times(min(card.light, 1)), border(), gNeon.times(min(0.7*card.light, 1)))
	v.c.strokeRoundBrush(ox, oy, width, h, radius, 1, line)
	deleteBrush(line)
	if card.text <= 0 {
		return
	}
	v.fillRound(x+14, y+(h-34)/2, 34, 34, 9, gPink.times(0.14*card.text))
	iconBulb(v.c, ox+14+7, oy+(h-34)/2+7, gPink.times(card.text))
	f := ui(13, regular)
	lines := v.wrap(tip, f, width-tipTextInset-14)
	ty := y + (h-float32(len(lines))*f.height)/2
	for i, l := range lines {
		v.text(l, f, x+tipTextInset, ty+float32(i)*f.height, gFg.times(card.text))
	}
}
