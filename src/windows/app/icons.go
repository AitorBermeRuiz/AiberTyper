//go:build windows

package main

import "math"

// Line icons of the settings tabs, drawn in a 20 × 20 box: the counterparts of the SF Symbols in SettingsView.swift.
// Drawn by hand because the icon fonts of Windows 10 and 11 differ.

const iconStroke = 1.5

func iconKeyboard(c *canvas, x, y float32, col color) {
	c.strokeRound(x, y+3.5, 20, 13, 2.5, iconStroke, col)
	for row, n := range []int{5, 5} {
		for i := range n {
			c.fillRect(x+3.4+float32(i)*2.9, y+6.6+float32(row)*2.9, 1.6, 1.6, col)
		}
	}
	c.fillRound(x+5.5, y+12.4, 9, 1.6, 0.8, col)
}

func iconBooks(c *canvas, x, y float32, col color) {
	c.strokeRound(x+1, y+3.5, 5, 14.5, 1, iconStroke, col)
	c.strokeRound(x+6, y+1.5, 5, 16.5, 1, iconStroke, col)
	c.pen(iconStroke, col, func(pen uintptr) {
		c.polyline(pen, pointF{x + 1.8, y + 7}, pointF{x + 5.2, y + 7})
		c.polyline(pen, pointF{x + 6.8, y + 14.2}, pointF{x + 10.2, y + 14.2})
		c.polyline(pen, pointF{x + 12.2, y + 4.6}, pointF{x + 15.8, y + 3.8}, pointF{x + 18.9, y + 16.5}, pointF{x + 15.3, y + 17.3},
			pointF{x + 12.2, y + 4.6})
	})
}

func iconChart(c *canvas, x, y float32, col color) {
	c.pen(iconStroke, col, func(pen uintptr) {
		c.polyline(pen, pointF{x + 1.5, y + 2.5}, pointF{x + 1.5, y + 17.5}, pointF{x + 18.5, y + 17.5})
		c.polyline(pen, pointF{x + 4.5, y + 13}, pointF{x + 8.5, y + 8.5}, pointF{x + 11.5, y + 11.5}, pointF{x + 17.5, y + 4.5})
		c.polyline(pen, pointF{x + 13.3, y + 4.2}, pointF{x + 17.8, y + 4.2}, pointF{x + 17.8, y + 8.7})
	})
}

func iconBulb(c *canvas, x, y float32, col color) {
	c.pen(iconStroke, col, func(pen uintptr) {
		// The glass: most of a circle, then down to the neck on both sides.
		const cx, cy, r = 10, 7, 5.6
		pts := []pointF{{x + 7.6, y + 14.6}, {x + 7.6, y + 13}}
		for a := 125.0; a <= 415; a += 10 {
			sin, cos := math.Sincos(a * math.Pi / 180)
			pts = append(pts, pointF{x + cx + r*float32(cos), y + cy + r*float32(sin)})
		}
		pts = append(pts, pointF{x + 12.4, y + 13}, pointF{x + 12.4, y + 14.6}, pointF{x + 7.6, y + 14.6})
		c.polyline(pen, pts...)
		c.polyline(pen, pointF{x + 7.9, y + 16.9}, pointF{x + 12.1, y + 16.9})
		c.polyline(pen, pointF{x + 9.2, y + 19}, pointF{x + 10.8, y + 19})
	})
}

func iconTrophy(c *canvas, x, y float32, col color) {
	c.pen(iconStroke, col, func(pen uintptr) {
		c.polyline(pen, pointF{x + 5.5, y + 2}, pointF{x + 14.5, y + 2}, pointF{x + 14.5, y + 7})
		c.arc(pen, x+5.5, y+2.5, 9, 9, 0, 180)
		c.polyline(pen, pointF{x + 5.5, y + 7}, pointF{x + 5.5, y + 2})
		c.polyline(pen, pointF{x + 5.5, y + 3.8}, pointF{x + 2, y + 3.8})
		c.arc(pen, x+2, y+0.6, 7, 7.4, 90, 85)
		c.polyline(pen, pointF{x + 14.5, y + 3.8}, pointF{x + 18, y + 3.8})
		c.arc(pen, x+11, y+0.6, 7, 7.4, 5, 85)
		c.polyline(pen, pointF{x + 10, y + 11.5}, pointF{x + 10, y + 16})
		c.polyline(pen, pointF{x + 6.5, y + 17.8}, pointF{x + 13.5, y + 17.8})
	})
}

// iconChevron points left (dir -1) or right (dir 1), centered on (cx, cy).
func iconChevron(c *canvas, cx, cy, dir float32, col color) {
	c.pen(1.8, col, func(pen uintptr) {
		c.polyline(pen, pointF{cx - 2*dir, cy - 4.5}, pointF{cx + 2.4*dir, cy}, pointF{cx - 2*dir, cy + 4.5})
	})
}

func iconCheck(c *canvas, x, y float32, col color) {
	c.pen(2, col, func(pen uintptr) {
		c.polyline(pen, pointF{x + 3.8, y + 8.3}, pointF{x + 6.8, y + 11.3}, pointF{x + 12.2, y + 5})
	})
}
