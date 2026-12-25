//go:build windows

package main

import (
	"encoding/json"
	"fmt"
	"math"
	"os"
	"strings"
	"sync"
	"syscall"
	"time"
	"unsafe"

	"aibertyper/typer"
)

// The online ranking: sending a finished round, and the Ranking tab of the settings window (rankingTab in
// SettingsView.swift). Without a name there is no request at all.

// rankingTab is the tab's state. Requests run on goroutines and come back to the main thread through app.post.
type rankingTab struct {
	a     *app
	name  typer.NameField
	lang  typer.Lang // empty: the session's
	pack  string     // collection id; empty: the session's when it has a ranking
	board *typer.RankingBoard
	// shown is the ranking board belongs to, or is loading for.
	shown           string
	loading, failed bool
	// unsaved: the name could not be written to settings.json; opening the tab or editing the name tries again.
	unsaved bool
	// stale: a round reached the server after the board was read.
	stale bool
	// readAt is when the board shown was asked for: opening the tab reads it again once it is boardAge old.
	readAt time.Time
	// load counts requests, so an answer to an older choice is dropped.
	load int
}

const (
	rankingTitle  = "Ranking"
	rankingNameID = "ranking-name"
	// boardAge: other people's rounds show up, and switching between windows does not ask the server each time.
	boardAge = time.Minute
)

// rankingServer is the server's address: the bench gives its own, or none, and never reaches the real ranking.
func (a *app) rankingServer() string {
	if a.bench != nil {
		return os.Getenv("AIBER_RANKING_URL")
	}
	return typer.RankingServer
}

func (a *app) startRanking() {
	a.ranking = &rankingTab{a: a, name: typer.NewNameField(a.session.RankingName())}
	server := a.rankingServer()
	if server == "" {
		return
	}
	// Fire and forget: a failure changes nothing in the app.
	a.session.SendScore = func(score typer.RankingScore) {
		body, err := json.Marshal(score)
		if err != nil {
			return
		}
		go func() {
			if _, err := request("POST", server+"/scores", body); err == nil {
				a.post(a.ranking.sent)
			}
		}()
	}
}

// sent runs once the server has a new round: the ranking on screen is read again, even with an older read on its way.
// With the tab closed it waits for the next opening.
func (t *rankingTab) sent() {
	t.stale = true
	if t.onScreen() {
		t.refresh(false)
		t.a.settingsWin.invalidate()
	}
}

func (t *rankingTab) onScreen() bool {
	w := t.a.settingsWin
	return w.hwnd != 0 && t.a.settingsPages()[w.page].title == rankingTitle
}

// posted holds the functions other goroutines hand to the main thread.
var posted struct {
	sync.Mutex
	queue []func()
}

// post runs f on the main thread.
func (a *app) post(f func()) {
	posted.Lock()
	posted.queue = append(posted.queue, f)
	posted.Unlock()
	pPostMessageW.Call(a.owner, wmAppPosted, 0, 0)
}

func runPosted() {
	posted.Lock()
	queue := posted.queue
	posted.queue = nil
	posted.Unlock()
	for _, f := range queue {
		f()
	}
}

func (t *rankingTab) choice() (typer.Lang, string) {
	lang, pack := t.lang, t.pack
	if lang == "" {
		lang = t.a.session.Lang
	}
	if pack == "" {
		if pack = t.a.session.Collection.ID; !typer.IsBuiltIn(pack) {
			pack = typer.General.ID
		}
	}
	return lang, pack
}

// The language and the collection are picked apart: the one not picked keeps following the session's.
func (t *rankingTab) pickLang(lang typer.Lang) {
	t.lang = lang
	t.refresh(true)
}

func (t *rankingTab) pickPack(pack string) {
	t.pack = pack
	t.refresh(true)
}

// open runs when the tab appears and when the window becomes active again: a round may have ended meanwhile.
func (t *rankingTab) open() {
	t.save()
	t.refresh(true)
}

func (t *rankingTab) save() { t.unsaved = t.a.session.SetRankingName(string(t.name.Text)) != nil }

// refresh loads the ranking chosen when it is not the one shown, or a newer round is in it; opened also after a failure
// and when the one shown is old. Typing the name passes false, so a letter never asks again.
func (t *rankingTab) refresh(opened bool) {
	server := t.a.rankingServer()
	if !t.a.session.InRanking() || server == "" {
		t.load++
		t.board, t.shown, t.loading, t.failed = nil, "", false, false
		return
	}
	lang, pack := t.choice()
	chosen := string(lang) + "/" + pack
	if chosen == t.shown && !t.stale && !(opened && (t.failed || now().Sub(t.readAt) > boardAge)) {
		return
	}
	if chosen != t.shown {
		t.board = nil // the same ranking stays on screen while it is read again
	}
	t.shown, t.stale, t.loading, t.failed = chosen, false, true, false
	t.readAt = now()
	t.load++
	load, path := t.load, typer.RankingPath(lang, pack, t.a.session.RankingDevice())
	go func() {
		var board typer.RankingBoard
		data, err := request("GET", server+path, nil)
		if err == nil {
			board, err = typer.ParseRankingBoard(data)
		}
		t.a.post(func() {
			if load != t.load {
				return // a newer choice is loading, or the name was emptied
			}
			t.loading, t.failed = false, err != nil
			if err == nil {
				t.board = &board
			}
			t.a.settingsWin.invalidate()
		})
	}()
}

// edit changes the name; every change is saved, as in the Mac app.
func (t *rankingTab) edit(change func(*typer.NameField)) {
	change(&t.name)
	t.save()
	t.refresh(false)
	t.a.settingsWin.invalidate()
}

func (t *rankingTab) editing() bool { return t.a.settingsWin.focus == rankingNameID }

// key edits the name while it has the focus. Tab, Esc and the keys that scroll stay the window's.
func (t *rankingTab) key(vk int) bool {
	if !t.editing() {
		return false
	}
	switch vk {
	case typer.VKTab, typer.VKEscape, typer.VKUp, typer.VKDown, typer.VKPrior, typer.VKNext:
		return false
	}
	ctrl := keyDown(typer.VKControl) && !keyDown(typer.VKMenu) // Ctrl+Alt is AltGr
	f := &t.name
	switch {
	case vk == typer.VKBack && ctrl:
		t.edit(func(f *typer.NameField) { *f = typer.NameField{} })
	case vk == typer.VKBack:
		t.edit(func(f *typer.NameField) { f.Delete(false) })
	case vk == typer.VKDelete:
		t.edit(func(f *typer.NameField) { f.Delete(true) })
	case vk == typer.VKLeft:
		f.Move(f.Cursor - 1)
	case vk == typer.VKRight:
		f.Move(f.Cursor + 1)
	case vk == typer.VKHome:
		f.Move(0)
	case vk == typer.VKEnd:
		f.Move(len(f.Text))
	case vk == 'A' && ctrl:
		f.SelectAll()
	case vk == 'V' && ctrl:
		t.edit(func(f *typer.NameField) { f.Insert(clipboardText(t.a.owner)) })
	}
	t.a.settingsWin.invalidate()
	return true
}

func (t *rankingTab) char(r rune) {
	if t.editing() && r >= ' ' && r != 0x7F {
		t.edit(func(f *typer.NameField) { f.Insert(string(r)) })
	}
}

// draw lays out the tab from y down; returns its height.
func (t *rankingTab) draw(v *view, x, y, w float32) float32 {
	top := y
	s := t.a.session
	y += v.section("Participar", x, y)
	const fieldW = 220
	title, detail := ui(13, medium), ui(12, regular)
	v.text("Nombre", title, x, y+10, gFg)
	h := 10 + title.height + 2 + v.paragraph("Vacío: no participas y la app no usa la red. Cuentan las rondas de "+
		"colecciones integradas con al menos un 95 % de precisión.", detail, x, y+12+title.height, w-fieldW-24, muted()) + 10
	t.nameField(v, x+w-fieldW, y+h/2, fieldW)
	if t.unsaved {
		h += v.paragraph("No se pudo guardar el nombre: al reiniciar la app volverá el anterior. Vuelve a abrir esta pestaña para reintentarlo.",
			detail, x, y+h, w, gNeon) + 10
	}
	v.rule(x, y+h, w)
	y += h + 1

	lang, pack := t.choice()
	headH := v.section("Mejores rondas", x, y)
	v.choice("ranking-", []string{typer.ES.Label(), typer.EN.Label()}, langIndex(lang), x+w, y+headH-16, func(i int) {
		t.pickLang([]typer.Lang{typer.ES, typer.EN}[i])
	})
	y += headH + 8

	// The built-in collections, all in sight instead of the Mac's menu.
	saved := v.dry
	px, pillH := x, ui(12, bold).height+6
	for _, c := range typer.BuiltIn {
		v.dry = true
		cw := v.pill("", c.Name, c.ID == pack, 0, 0, nil)
		v.dry = saved
		if px > x && px+cw > x+w {
			px = x
			y += pillH + 6
		}
		px += v.pill("ranking-"+c.ID, c.Name, c.ID == pack, px, y+pillH/2, func() { t.pickPack(c.ID) }) + 14
	}
	y += pillH + 12

	note := func(text string, col color) float32 {
		return y + 8 + v.paragraph(text, ui(13, regular), x, y+8, w, col) - top
	}
	switch {
	case !s.InRanking():
		return note("Escribe un nombre para participar y ver el ranking.", muted())
	case t.board != nil && len(t.board.Top) == 0:
		return note("Todavía nadie en este ranking.", muted())
	case t.board != nil:
		for _, r := range t.board.Top {
			y += t.row(v, r, x, y, w)
		}
		if t.board.Me != nil {
			v.fillRound(x, y+6, w, 1, 0, muted())
			y += 13
			y += t.row(v, *t.board.Me, x, y, w)
		}
		return y - top
	case t.failed:
		return note("No se pudo cargar el ranking.", gNeon)
	}
	return note("Cargando…", muted())
}

// row is one ranking line; this PC's own row in pink. Returns its height.
func (t *rankingTab) row(v *view, r typer.RankingRow, x, y, w float32) float32 {
	const pad = 7
	rankF, nameF, wpmF := mono(13, false), ui(13, regular), mono(13, true)
	h := max(rankF.height, nameF.height) + 2*pad
	rankC, nameC := muted(), color(gFg)
	if r.Mine {
		rankC, nameC, nameF = gPink, gPink, ui(13, bold)
		v.fillRound(x-8, y+1, w+16, h-2, 6, gPink.times(0.1))
	}
	wpm := fmt.Sprintf("%d ppm", int(math.Round(r.WPM)))
	v.text(fmt.Sprint(r.Rank), rankF, x, y+(h-rankF.height)/2, rankC)
	name := r.Name
	if room := w - 36 - 90; v.width(name, nameF) > room {
		name = v.fit(name, nameF, room)
	}
	v.text(name, nameF, x+36, y+(h-nameF.height)/2, nameC)
	v.text(wpm, wpmF, x+w-v.width(wpm, wpmF), y+(h-wpmF.height)/2, nameC)
	v.rule(x, y+h, w)
	return h + 1
}

// nameField draws the text field, centered on cy. A name wider than the field shows the part around the cursor.
func (t *rankingTab) nameField(v *view, x, cy, w float32) {
	const pad = 8
	f, h := ui(13, regular), ui(13, regular).height+8
	y := cy - h/2
	hovered := v.button(rankingNameID, x, y, w, h, func() {
		t.a.settingsWin.focus = rankingNameID
		t.name.Move(len(t.name.Text))
	})
	focused := t.editing()
	edge := muted().times(0.6)
	switch {
	case focused:
		edge = gPink
	case hovered:
		edge = muted()
	}
	v.strokeRound(x, y, w, h, 5, 1, edge)
	text, cursor := t.name.Text, t.name.Cursor
	if len(text) == 0 {
		v.text("Tu nombre", f, x+pad, y+4, muted().times(0.6))
	}
	from, to := 0, len(text)
	for from < cursor && v.width(string(text[from:cursor]), f) > w-2*pad {
		from++
	}
	for to > cursor && v.width(string(text[from:to]), f) > w-2*pad {
		to--
	}
	seen := string(text[from:to])
	if focused && t.name.Selected {
		v.fillRound(x+pad-2, y+3, v.width(seen, f)+4, h-6, 3, gPink.times(0.35))
	}
	v.text(seen, f, x+pad, y+4, gFg)
	if focused && !t.name.Selected {
		v.fillRound(x+pad+v.width(string(text[from:cursor]), f), y+4, 1.5, h-8, 0, gPink)
	}
}

// clipboardText is the text on the clipboard, or nothing.
func clipboardText(owner uintptr) string {
	if ok, _, _ := user32.NewProc("OpenClipboard").Call(owner); ok == 0 {
		return ""
	}
	defer user32.NewProc("CloseClipboard").Call()
	h, _, _ := user32.NewProc("GetClipboardData").Call(13) // CF_UNICODETEXT
	if h == 0 {
		return ""
	}
	p, _, _ := kernel32.NewProc("GlobalLock").Call(h)
	if p == 0 {
		return ""
	}
	defer kernel32.NewProc("GlobalUnlock").Call(h)
	size, _, _ := kernel32.NewProc("GlobalSize").Call(h)
	// A name has 24 characters: the start of a long text is enough.
	u := make([]uint16, min(int(size)/2, 256))
	if len(u) == 0 {
		return ""
	}
	kernel32.NewProc("RtlMoveMemory").Call(uintptr(unsafe.Pointer(&u[0])), p, uintptr(len(u)*2))
	return typer.Normalize(strings.TrimSpace(syscall.UTF16ToString(u)))
}
