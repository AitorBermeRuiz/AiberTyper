package typer

import (
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"slices"
	"strings"
	"unicode"
)

// RankingServer keeps the online ranking: the best round per device, language and built-in collection (see server/).
const RankingServer = "https://aibertyper-ranking.aitorbermeruiz.workers.dev"

// maxRankingName is the server's limit for a name, in Unicode code points.
const maxRankingName = 24

// RankingScore is the body of POST /scores.
type RankingScore struct {
	Device     string  `json:"device"`
	Name       string  `json:"name"`
	Lang       Lang    `json:"lang"`
	Collection string  `json:"collection"`
	WPM        float64 `json:"wpm"`
	Accuracy   float64 `json:"accuracy"`
}

// RankingRow is one row of GET /scores; device ids never come back.
type RankingRow struct {
	Rank     int     `json:"rank"`
	Name     string  `json:"name"`
	WPM      float64 `json:"wpm"`
	Accuracy float64 `json:"accuracy"`
	Mine     bool    `json:"mine"`
}

// RankingBoard is the top 20, and the device's own row when it is outside them.
type RankingBoard struct {
	Top []RankingRow `json:"top"`
	Me  *RankingRow  `json:"me"`
}

// NewRankingScore is the score a saved round sends; false when it does not count: a name the server refuses (trimmed,
// 1–24 code points, no control or format characters), a user collection or under 95 % accuracy.
func NewRankingScore(name, collection, device string, r RoundResult) (RankingScore, bool) {
	name = strings.TrimSpace(name)
	n := len([]rune(name))
	if n < 1 || n > maxRankingName || strings.ContainsFunc(name, refusedInName) || !IsBuiltIn(collection) || r.Accuracy < 0.95 {
		return RankingScore{}, false
	}
	return RankingScore{Device: device, Name: name, Lang: r.Lang, Collection: collection, WPM: r.WPM, Accuracy: r.Accuracy}, true
}

func refusedInName(r rune) bool { return unicode.In(r, unicode.Cc, unicode.Cf) }

// IsBuiltIn: only the built-in collections have a ranking.
func IsBuiltIn(collection string) bool {
	return slices.ContainsFunc(BuiltIn, func(c Collection) bool { return c.ID == collection })
}

// RankingPath is the path and query of GET /scores; without a device no row is marked as the user's own.
func RankingPath(lang Lang, collection, device string) string {
	q := url.Values{"lang": {string(lang)}, "collection": {collection}}
	if device != "" {
		q.Set("device", device)
	}
	return "/scores?" + q.Encode()
}

// ParseRankingBoard reads the body of GET /scores.
func ParseRankingBoard(data []byte) (RankingBoard, error) {
	var b RankingBoard
	if err := json.Unmarshal(data, &b); err != nil {
		return RankingBoard{}, err
	}
	if b.Top == nil {
		return RankingBoard{}, errors.New("ranking: no top in the answer")
	}
	return b, nil
}

// newDeviceID is a random (version 4) UUID.
func newDeviceID() string {
	var b [16]byte
	rand.Read(b[:]) // never fails (crypto/rand)
	b[6] = b[6]&0x0F | 0x40
	b[8] = b[8]&0x3F | 0x80
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[:4], b[4:6], b[6:8], b[8:10], b[10:])
}

// NameField is the text field of the ranking name, which the app draws by hand: what each edit leaves, with no more
// characters than the server takes. Selected is Ctrl+A: the next edit replaces everything.
type NameField struct {
	Text     []rune
	Cursor   int
	Selected bool
}

func NewNameField(name string) NameField {
	r := []rune(name)
	return NameField{Text: r, Cursor: len(r)}
}

// Insert types or pastes s at the cursor. Characters the server refuses are dropped, and so is what does not fit.
func (f *NameField) Insert(s string) {
	var in []rune
	for _, r := range s {
		if !refusedInName(r) && r != unicode.ReplacementChar {
			in = append(in, r)
		}
	}
	if len(in) == 0 {
		return
	}
	f.clearSelected()
	in = in[:min(len(in), max(0, maxRankingName-len(f.Text)))]
	f.Text = slices.Insert(f.Text, f.Cursor, in...)
	f.Cursor += len(in)
}

// Delete removes the character before the cursor, or after it with forward (Supr).
func (f *NameField) Delete(forward bool) {
	if f.clearSelected() {
		return
	}
	at := f.Cursor
	if !forward {
		at--
	}
	if at < 0 || at >= len(f.Text) {
		return
	}
	f.Text = slices.Delete(f.Text, at, at+1)
	f.Cursor = at
}

// Move puts the cursor at a position, kept inside the text.
func (f *NameField) Move(to int) {
	f.Selected = false
	f.Cursor = min(max(to, 0), len(f.Text))
}

func (f *NameField) SelectAll() { f.Selected, f.Cursor = len(f.Text) > 0, len(f.Text) }

func (f *NameField) clearSelected() bool {
	if !f.Selected {
		return false
	}
	*f = NameField{}
	return true
}
