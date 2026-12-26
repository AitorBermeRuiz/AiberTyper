//go:build windows

package main

import (
	"os"
	"strings"
	"unsafe"

	"aibertyper/typer"
)

// The Ajustes and Colecciones tabs, and the controls every tab shares.

// version is set by the build (src/windows/build.sh), like the version in the file properties.
var version = "dev"

// section is a small spaced-out heading in muted uppercase; returns its height, margins included.
func (v *view) section(title string, x, y float32) float32 {
	f := cached(fontKey{kind: "section"}, func() *font {
		f := newFont(ff.mono, 11, fontBold)
		f.tracking = 2
		return f
	})
	v.text(strings.ToUpper(title), f, x, y+22, muted())
	return 22 + f.height + 10
}

func (v *view) rule(x, y, w float32) { v.fillRound(x, y, w, 1, 0, border()) }

// link is a text button ending at right, centered on cy; returns its left edge.
func (v *view) link(id, text string, right, cy float32, action func()) float32 {
	f := ui(12, semibold)
	w := v.width(text, f)
	col := gPink
	if v.button(id, right-w, cy-f.height/2-3, w, f.height+6, action) {
		col = gNeon
	}
	v.text(text, f, right-w, cy-f.height/2, col)
	return right - w
}

// choice is a capsule of labels ending at right with one filled; pick gets the index of another one when clicked.
func (v *view) choice(id string, labels []string, selected int, right, cy float32, pick func(int)) {
	font := func(i int) *font {
		if i == selected {
			return ui(12, bold)
		}
		return ui(12, regular)
	}
	h := ui(12, regular).height + 6
	total := float32(4)
	for i, l := range labels {
		total += v.width(l, font(i)) + 24
	}
	x := right - total
	v.strokeRound(x, cy-h/2-2, total, h+4, h/2+2, 1, muted().times(0.6))
	x += 2
	for i, l := range labels {
		f := font(i)
		w := v.width(l, f) + 24
		fg := opaque | 0xD9CCD0
		if i == selected {
			v.fillRound(x, cy-h/2, w, h, h/2, gPink)
			fg = gBg
		} else if v.button(id+l, x, cy-h/2, w, h, func() { pick(i) }) {
			fg = gFg
		}
		v.text(l, f, x+12, cy-f.height/2, fg)
		x += w
	}
}

// checkbox is a box with its title and an optional detail under it; returns its height.
func (v *view) checkbox(id, title, detail string, on bool, x, y float32, action func()) float32 {
	f, df := ui(13, regular), ui(12, regular)
	w, h := v.width(title, f), f.height
	if detail != "" {
		w, h = max(w, v.width(detail, df)), h+2+df.height
	}
	hovered := v.button(id, x, y+7, 26+w, h+6, action)
	top := y + 10
	by := top + (f.height-16)/2
	switch {
	case on:
		fill := gPink
		if hovered {
			fill = gNeon
		}
		v.fillRound(x, by, 16, 16, 4, fill)
		if !v.dry {
			iconCheck(v.c, v.ox+x, v.oy+by, gBg)
		}
	case hovered:
		v.strokeRound(x, by, 16, 16, 4, 1, gPink)
	default:
		v.strokeRound(x, by, 16, 16, 4, 1, muted())
	}
	v.text(title, f, x+26, top, gFg)
	if detail != "" {
		v.text(detail, df, x+26, top+f.height+2, muted())
	}
	return h + 20
}

// row is a title over a muted detail with a line under it; returns the middle, for the control on its right, and its height.
func (v *view) row(title, detail string, detailColor color, x, y, w float32) (cy, h float32) {
	f, df := ui(13, medium), ui(12, regular)
	h = 10 + f.height + 2 + df.height + 10
	v.text(title, f, x, y+10, gFg)
	v.text(detail, df, x, y+10+f.height+2, detailColor)
	v.rule(x, y+h, w)
	return y + h/2, h + 1
}

// capsule is a text button in a capsule; returns its width.
func (v *view) capsule(id, title string, primary bool, x, y float32, action func()) float32 {
	f := ui(12, semibold)
	w, h := v.width(title, f)+24, f.height+10
	hovered := v.button(id, x, y, w, h, action)
	fg := gFg
	switch {
	case primary:
		fg = gBg
		fill := gPink
		if hovered {
			fill = gNeon
		}
		v.fillRound(x, y, w, h, h/2, fill)
	case hovered:
		fg = gPink
		v.strokeRound(x, y, w, h, h/2, 1, gPink)
	default:
		v.strokeRound(x, y, w, h, h/2, 1, muted().times(0.6))
	}
	v.text(title, f, x+12, y+5, fg)
	return w
}

func langIndex(l typer.Lang) int {
	if l == typer.EN {
		return 1
	}
	return 0
}

func (w *settingsWindow) drawGeneral(v *view, x, y, width float32) float32 {
	a, s := w.app, w.app.session
	right := x + width
	top := y

	y += v.section("Atajo", x, y)
	detail, detailColor := "Funciona desde cualquier app.", muted()
	if !a.hotKeyOK {
		detail, detailColor = "Otra app ya lo usa: cámbialo para poder abrir el panel.", gNeon
	}
	cy, h := v.row("Abrir el panel", detail, detailColor, x, y, width)
	left := v.link("hotkey", "Cambiar", right, cy, a.changeHotKey)
	f := mono(13, true)
	keyW := v.width(a.hotKey.Label(), f) + 14
	v.strokeRound(left-12-keyW, cy-f.height/2-3, keyW, f.height+6, 5, 1, muted().times(0.6))
	v.text(a.hotKey.Label(), f, left-12-keyW+7, cy-f.height/2, gFg)
	y += h

	y += v.section("Frases", x, y)
	cy, h = v.row("Idioma", "Tab lo cambia en el panel.", muted(), x, y, width)
	v.choice("lang-", []string{typer.ES.Label(), typer.EN.Label()}, langIndex(s.Lang), right, cy, func(int) { s.ToggleLanguage() })
	y += h
	cy, h = v.row("Colección activa", "Se elige en Colecciones o con Shift+Tab en el panel.", muted(), x, y, width)
	name := s.Collection.Name
	if nf := ui(12, semibold); v.width(name, nf) > 200 {
		name = v.fit(name, nf, 200)
	}
	v.link("collection", name+" ›", right, cy, func() { w.setPage(1) })
	y += h

	y += v.section("Panel", x, y)
	y += v.checkbox("ghost", "Mostrar tu marca en la barra de progreso", "Una marca avanza al ritmo de tu media reciente.",
		s.ShowsGhost(), x, y, s.ToggleGhost)
	y += v.checkbox("caret", "Cursor que se desliza", "El cursor se desliza de una letra a la siguiente.",
		s.SmoothCaret(), x, y, s.ToggleSmoothCaret)

	y += v.section("Importar", x, y)
	y += v.checkbox("import-help", "Mostrar el formato al importar", "", !a.settings.HideImportHelp, x, y, func() {
		a.settings.HideImportHelp = !a.settings.HideImportHelp
		a.settings.Save()
	})

	y += v.section("Inicio", x, y)
	y += v.checkbox("login", "Abrir al iniciar sesión", "", loginItemOn(), x, y, a.toggleLoginItem)

	y += 14
	foot := ui(12, regular)
	v.text("Aiber Typer", foot, x, y, muted())
	v.text("v"+version, foot, right-v.width("v"+version, foot), y, muted())
	return y + foot.height - top
}

func (w *settingsWindow) drawCollections(v *view, x, y, width float32) float32 {
	a, s := w.app, w.app.session
	top := y
	// The buttons go above the list, so a long one never pushes them off the window.
	y += 20
	bw := v.capsule("import", "Importar…", true, x, y, a.importCollections)
	v.capsule("folder", "Abrir carpeta", false, x+bw+10, y, a.openCollectionsFolder)
	h := ui(12, semibold).height + 10
	hint := ui(12, regular)
	const hintText = " marca una colección como favorita"
	hx := x + width - v.width(hintText, hint) - v.width("☆", symbol(12))
	v.text("☆", symbol(12), hx, y+(h-symbol(12).height)/2, muted())
	v.text(hintText, hint, x+width-v.width(hintText, hint), y+(h-hint.height)/2, muted())
	y += h + 14
	for _, p := range s.Problems {
		y += v.paragraph(p, hint, x, y, width, gNeon) + 8
	}

	list := s.SortedCollections()
	rowH := ui(15, regular).height + 14
	v.strokeRound(x, y, width, 12+float32(len(list))*(rowH+2)-2, 10, 1, border())
	y += 6
	for _, c := range list {
		w.collectionRow(v, c, x+6, y, width-12, rowH)
		y += rowH + 2
	}
	return y + 4 - top
}

func (w *settingsWindow) collectionRow(v *view, c typer.Collection, x, y, width, h float32) {
	s := w.app.session
	active, favorite := c.ID == s.Collection.ID, s.Favorites[c.ID]
	hovered := v.button("pack-"+c.ID, x, y, width, h, func() { s.Choose(c) })
	star := v.button("star-"+c.ID, x+4, y, 32, h, func() { s.ToggleFavorite(c.ID) }) // on top of the row
	f, fg, detail := ui(15, regular), gFg, muted()
	switch {
	case active:
		f, fg, detail = ui(15, bold), gBg, gBg
		v.fillRound(x, y, width, h, 6, gPink)
	case hovered || star:
		v.fillRound(x, y, width, h, 6, gPink.times(0.15))
	}
	mark, markColor := "☆", detail
	if favorite {
		mark = "★"
	}
	if !active && (favorite || star) {
		markColor = gYellow
	}
	v.text(mark, symbol(15), x+12, y+(h-symbol(15).height)/2, markColor)

	df := ui(12, regular)
	count := plural(len(c.Quotes(s.Lang)), "frase", "frases")
	if active {
		count += " · activa"
	}
	countX := x + width - 12 - v.width(count, df)
	v.text(count, df, countX, y+(h-df.height)/2, detail)

	x += 38
	file, isFile := strings.CutPrefix(c.ID, "file:")
	tf := mono(11, false)
	room := countX - 12 - x
	if isFile {
		if v.width(file, tf) > 170 {
			file = v.fit(file, tf, 170)
		}
		room -= v.width(file, tf) + 20
	}
	name := c.Name
	if v.width(name, f) > room {
		name = v.fit(name, f, room)
	}
	v.text(name, f, x, y+(h-f.height)/2, fg)
	if isFile {
		x += v.width(name, f) + 10
		tagColor := muted().times(0.6)
		if active {
			tagColor = gBg
		}
		v.strokeRound(x, y+(h-tf.height)/2-1, v.width(file, tf)+10, tf.height+2, 3, 1, tagColor)
		v.text(file, tf, x+5, y+(h-tf.height)/2, detail)
	}
}

func (a *app) openCollectionsFolder() {
	folder := a.session.Folder
	os.MkdirAll(folder, 0o755)
	pShellExecuteW.Call(0, uintptr(unsafe.Pointer(wstr("open"))), uintptr(unsafe.Pointer(wstr(folder))), 0, 0, swShowNormal)
}
