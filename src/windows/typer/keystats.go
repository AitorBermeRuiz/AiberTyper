package typer

import (
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"math"
	"os"
	"slices"
	"strings"
)

// Tally counts the right and wrong keystrokes of a key or a pair.
type Tally struct {
	Hits   float64 `json:"hits"`
	Misses float64 `json:"misses"`
}

func (t Tally) count() float64 { return t.Hits + t.Misses }

func (t Tally) rate() float64 {
	if t.count() == 0 {
		return 0
	}
	return t.Misses / t.count()
}

func (t *Tally) add(hit bool) {
	if hit {
		t.Hits++
	} else {
		t.Misses++
	}
}

func (t Tally) faded() Tally { return Tally{t.Hits * fade, t.Misses * fade} }

// floor is the lower end of the miss rate's 90 % confidence interval (Wilson): how bad the key is at least.
func (t Tally) floor() float64 {
	z, n, p := 1.645, t.count(), t.rate()
	return (p + z*z/(2*n) - z*math.Sqrt(p*(1-p)/n+z*z/(4*n*n))) / (1 + z*z/n)
}

// Timing is the seconds spent on the timed keystrokes of a key or a pair, as totals: never a keystroke or a time of its own.
type Timing struct {
	Count   float64 `json:"count"`
	Sum     float64 `json:"sum"`
	Squares float64 `json:"squares"`
}

func (t Timing) mean() float64 {
	if t.Count == 0 {
		return 0
	}
	return t.Sum / t.Count
}

func (t *Timing) add(time float64) {
	t.Count++
	t.Sum += time
	t.Squares += time * time
}

func (t Timing) faded() Timing { return Timing{t.Count * fade, t.Sum * fade, t.Squares * fade} }

// floor is the lower end of the mean time's 90 % confidence interval: how slow the key is at least.
func (t Timing) floor() float64 {
	variance := 0.0
	if t.Count > 1 {
		variance = max(0, (t.Squares-t.Sum*t.Sum/t.Count)/(t.Count-1))
	}
	return t.mean() - 1.645*math.Sqrt(variance/t.Count)
}

const (
	// enough is the keystrokes a key or a pair needs before it can count as weak, and the timed ones before it can
	// count as slow.
	enough = 20
	// fade is what a round leaves of the earlier counts of the keys and pairs it contains.
	fade = 0.98
	// skipped stands for the typed character when the user jumped to the letter after the expected one.
	skipped = "skip"
)

// KeyStats is what the user gets wrong or hesitates on, learned from the keystrokes of every finished round: counts and
// times per key and per pair of keys, and what was typed instead. For the keys and pairs a round contains, recent rounds
// weigh more, so it follows the user as they improve; a key the user stops typing keeps its counts.
// The JSON names are the stats.json format, the same as on the Mac: renaming one drops the saved stats.
type KeyStats struct {
	// Keys is by expected key, lowercased.
	Keys map[string]Tally `json:"keys"`
	// Pairs is by the key before plus the expected key, both lowercased.
	Pairs map[string]Tally `json:"pairs"`
	// Slips is by expected key: what was typed instead, and how often.
	Slips map[string]map[string]float64 `json:"slips"`
	// KeyTimes and PairTimes are like Keys and Pairs, for the keystrokes that have a time.
	KeyTimes  map[string]Timing `json:"keyTimes"`
	PairTimes map[string]Timing `json:"pairTimes"`
}

func NewKeyStats() KeyStats {
	return KeyStats{map[string]Tally{}, map[string]Tally{}, map[string]map[string]float64{}, map[string]Timing{}, map[string]Timing{}}
}

// LoadKeyStats reads the stats saved at path: empty when the file is missing, malformed or holds counts the app never
// writes. It fails when the file is there but cannot be read now (locked by an antivirus, say), so nobody saves over it.
// A file from before the timings has no time tables, the only optional ones.
func LoadKeyStats(path string) (KeyStats, error) {
	data, err := os.ReadFile(path)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return NewKeyStats(), err
	}
	s := KeyStats{}
	if err != nil || json.Unmarshal(unicodeText(data), &s) != nil || !s.valid() {
		return NewKeyStats(), nil
	}
	if s.KeyTimes == nil {
		s.KeyTimes = map[string]Timing{}
	}
	if s.PairTimes == nil {
		s.PairTimes = map[string]Timing{}
	}
	return s, nil
}

func (s *KeyStats) valid() bool {
	if s.Keys == nil || s.Pairs == nil || s.Slips == nil {
		return false
	}
	for _, table := range []map[string]Tally{s.Keys, s.Pairs} {
		for _, t := range table {
			if t.Hits < 0 || t.Misses < 0 {
				return false
			}
		}
	}
	for _, slips := range s.Slips {
		for _, n := range slips {
			if n < 0 {
				return false
			}
		}
	}
	for _, table := range []map[string]Timing{s.KeyTimes, s.PairTimes} {
		for _, t := range table {
			if t.Count < 0 || t.Sum < 0 || t.Squares < 0 {
				return false
			}
		}
	}
	return true
}

func (s *KeyStats) Save(path string) error {
	data, err := json.Marshal(s)
	if err != nil {
		return err
	}
	return writeAtomic(path, data)
}

// tallies copies what Progress compares, to keep it from before a round.
func (s *KeyStats) tallies() KeyStats {
	return KeyStats{Keys: maps.Clone(s.Keys), Pairs: maps.Clone(s.Pairs)}
}

// Learn adds the keystrokes of one round. First it fades by 2 % the counts of the keys and pairs the round contains,
// once each: a keystroke counts half after 34 rounds with its key, and a key the round lacks keeps its counts.
func (s *KeyStats) Learn(strokes []Stroke) {
	names := func(k Stroke) (key, pair string) {
		key = strings.ToLower(string(k.Expected))
		if k.Previous != 0 {
			pair = strings.ToLower(string(k.Previous)) + key
		}
		return key, pair
	}
	seen := map[string]bool{}
	for _, k := range strokes {
		key, pair := names(k)
		if !seen[key] {
			seen[key] = true
			fadeIn(s.Keys, key, Tally.faded)
			if composed(key) {
				delete(s.KeyTimes, key)
			}
			fadeIn(s.KeyTimes, key, Timing.faded)
			for typed := range s.Slips[key] {
				s.Slips[key][typed] *= fade
			}
		}
		if pair != "" && !seen[pair] { // a pair has two characters, so it never collides with a key
			seen[pair] = true
			fadeIn(s.Pairs, pair, Tally.faded)
			if composed(key) {
				delete(s.PairTimes, pair)
			}
			fadeIn(s.PairTimes, pair, Timing.faded)
		}
	}
	for _, k := range strokes {
		key, pair := names(k)
		hit := k.Typed == k.Expected
		change(s.Keys, key, func(t *Tally) { t.add(hit) })
		if pair != "" {
			change(s.Pairs, pair, func(t *Tally) { t.add(hit) })
		}
		if k.Time > 0 && !composed(key) && !composed(strings.ToLower(string(k.Typed))) {
			change(s.KeyTimes, key, func(t *Timing) { t.add(k.Time) })
			if pair != "" {
				change(s.PairTimes, pair, func(t *Timing) { t.add(k.Time) })
			}
		}
		if !hit {
			typed := string(k.Typed)
			if k.Typed == k.Next {
				typed = skipped
			}
			if s.Slips[key] == nil {
				s.Slips[key] = map[string]float64{}
			}
			s.Slips[key][typed]++
		}
	}
}

func fadeIn[T any](table map[string]T, key string, faded func(T) T) {
	if t, ok := table[key]; ok {
		table[key] = faded(t)
	}
}

func change[T any](table map[string]T, key string, f func(*T)) {
	t := table[key]
	f(&t)
	table[key] = t
}

// MissRate is the miss rate of key; false until it has enough keystrokes.
func (s *KeyStats) MissRate(key string) (float64, bool) {
	t := s.Keys[key]
	return t.rate(), t.count() >= enough
}

// WeakKeys are the keys that fail more than the user's keys do overall, worst first.
func (s *KeyStats) WeakKeys() []string {
	bar := s.overall()
	return above(s.Keys, Tally.count, Tally.floor, func(string) float64 { return bar })
}

// WeakPairs are the pairs whose second key fails more after the first one than it does anywhere, worst first.
func (s *KeyStats) WeakPairs() []string {
	bar := s.overall()
	return above(s.Pairs, Tally.count, Tally.floor, func(pair string) float64 {
		_, key := split(pair)
		return max(bar, s.Keys[key].rate())
	})
}

// SlowKeys are the keys that take longer than the user's keys do overall, slowest first.
func (s *KeyStats) SlowKeys() []string {
	bar := s.overallTime()
	return above(s.KeyTimes, func(t Timing) float64 { return t.Count }, Timing.floor, func(string) float64 { return bar })
}

// SlowPairs are the pairs whose second key takes longer after the first one than it does anywhere, slowest first.
func (s *KeyStats) SlowPairs() []string {
	bar := s.overallTime()
	return above(s.PairTimes, func(t Timing) float64 { return t.Count }, Timing.floor, func(pair string) float64 {
		_, key := split(pair)
		return max(bar, s.KeyTimes[key].mean())
	})
}

// above lists the keys of table with enough keystrokes whose floor passes bar, highest floor first.
func above[T any](table map[string]T, count, floor func(T) float64, bar func(string) float64) []string {
	var names []string
	for name, t := range table {
		if count(t) >= enough && floor(t) > bar(name) {
			names = append(names, name)
		}
	}
	slices.SortFunc(names, func(a, b string) int {
		fa, fb := floor(table[a]), floor(table[b])
		if fa > fb || fa == fb && a > b {
			return -1
		}
		return 1
	})
	return names
}

// Slowness is how much longer than the user's overall mean key takes, 0.4 for 40 % more; false until it has enough timed
// keystrokes.
func (s *KeyStats) Slowness(key string) (float64, bool) {
	bar, t := s.overallTime(), s.KeyTimes[key]
	if t.Count < enough || bar <= 0 { // 0 only in a hand-edited file
		return 0, false
	}
	return t.mean()/bar - 1, true
}

// Weight weighs a quote for PickQuotes: 1 with nothing weak or slow in it, 31 when every character is a weak or slow key
// or closes such a pair. A typical text holds a few percent of them, so they come up about twice as often.
// It is nil, which PickQuotes takes as an even draw, while there is nothing to practise.
func (s *KeyStats) Weight() func(Quote) float64 {
	practice := map[string]bool{}
	for _, list := range [][]string{s.WeakKeys(), s.SlowKeys(), s.WeakPairs(), s.SlowPairs()} {
		for _, name := range list {
			practice[name] = true
		}
	}
	if len(practice) == 0 {
		return nil
	}
	return func(q Quote) float64 {
		chars := []rune(strings.ToLower(q.Text))
		n := 0
		for i := range chars {
			if practice[string(chars[i])] || i > 0 && practice[string(chars[i-1:i+1])] {
				n++
			}
		}
		return 1 + 30*float64(n)/float64(max(len(chars), 1))
	}
}

// Tips is advice in Spanish for the weak keys, the weak pairs, the slow keys and the slow pairs, in that order, worst first.
func (s *KeyStats) Tips() []string {
	var tips []string
	for _, group := range []struct {
		names []string
		tip   func(string) string
	}{{s.WeakKeys(), s.weakKeyTip}, {s.WeakPairs(), s.weakPairTip}, {s.SlowKeys(), s.slowKeyTip}, {s.SlowPairs(), s.slowPairTip}} {
		for _, name := range group.names {
			if tip := group.tip(name); tip != "" {
				tips = append(tips, tip)
			}
		}
	}
	return tips
}

// Progress is the line in Spanish for a key, or else a pair, that was weak in before and no longer is because its own miss
// rate went down; empty when none did. A key that leaves the list only because the overall rate rose gets nothing.
func (s *KeyStats) Progress(before *KeyStats) string {
	improved := func(was, is map[string]Tally, weak, now []string) string {
		for _, name := range weak {
			if t, ok := is[name]; ok && !slices.Contains(now, name) && t.rate() < was[name].rate() {
				return name
			}
		}
		return ""
	}
	if key := improved(before.Keys, s.Keys, before.WeakKeys(), s.WeakKeys()); key != "" {
		return keyName(key) + " ya no es una tecla débil."
	}
	if pair := improved(before.Pairs, s.Pairs, before.WeakPairs(), s.WeakPairs()); pair != "" {
		first, key := split(pair)
		return keyName(key) + " después de " + keyName(first) + " ya no es un par débil."
	}
	return ""
}

// MissRateFinger is the miss rate of the letters finger index of FingerNames types; false until they have enough keystrokes.
func (s *KeyStats) MissRateFinger(index int) (float64, bool) {
	return s.rateWhere(func(column int) bool { return fingerID(column) == fingerColumns[index] })
}

// MissRateHand is the miss rate of the letters the left or the right hand types; false until they have enough keystrokes.
func (s *KeyStats) MissRateHand(left bool) (float64, bool) {
	return s.rateWhere(func(column int) bool { return isLeft(column) == left })
}

func (s *KeyStats) rateWhere(column func(int) bool) (float64, bool) {
	var total Tally
	for key, t := range s.Keys {
		if at, ok := placeOf(key); ok && column(at.column) {
			total.Hits += t.Hits
			total.Misses += t.Misses
		}
	}
	return total.rate(), total.count() >= enough
}

func (s *KeyStats) overall() float64 {
	var all Tally
	for _, t := range s.Keys {
		all.Hits += t.Hits
		all.Misses += t.Misses
	}
	return all.rate()
}

func (s *KeyStats) overallTime() float64 {
	var all Timing
	for _, t := range s.KeyTimes {
		all.Count += t.Count
		all.Sum += t.Sum
	}
	return all.mean()
}

// Tips.

// shortcut: assumes QWERTY letter positions (the same on Spanish and US keyboards), read the layout when a Dvorak or AZERTY user asks.

// KeyRows are the letter keys, top row first.
var KeyRows = []string{"qwertyuiop", "asdfghjklñ", "zxcvbnm"}

var (
	rowNames = []string{"superior", "central", "inferior"}
	fingers  = []string{"meñique", "anular", "corazón", "índice", "índice", "índice", "índice", "corazón", "anular", "meñique"}
	// fingerColumns is the fingerID of each letter finger, left pinky to right pinky (thumbs type no letter).
	fingerColumns = []int{0, 1, 2, 3, 6, 7, 8, 9}
	// FingerNames are the eight fingers that type letters, left pinky to right pinky; MissRateFinger takes an index into it.
	FingerNames = func() []string {
		names := make([]string, len(fingerColumns))
		for i, column := range fingerColumns {
			names[i] = finger(column)
		}
		return names
	}()
)

// keyColumns is the letter columns of a full row: the left hand types the first half, and a key mirrors the one at
// keyColumns - 1 - column.
const keyColumns = 10

type place struct{ row, column int }

// placeOf is where the letter key that types key sits; false for anything that is not a letter.
func placeOf(key string) (place, bool) {
	letter := strings.ToLower(key)
	if letter != "ñ" {
		letter = fold(letter)
	}
	for row, letters := range KeyRows {
		for column, r := range []rune(letters) {
			if string(r) == letter {
				return place{row, column}, true
			}
		}
	}
	return place{}, false
}

// composed tells a letter typed with a dead key first (´ then a): the round gets one character for two key presses, so its
// time says nothing about the key. ñ and ç have a key of their own.
func composed(key string) bool {
	return key != "ñ" && key != "ç" && foldMap[[]rune(key)[0]] != 0
}

// split gives the two keys of a pair.
func split(pair string) (first, key string) {
	r := []rune(pair)
	if len(r) == 0 { // only in a hand-edited file
		return "", ""
	}
	return string(r[:1]), string(r[1:])
}

func isLeft(column int) bool { return column < keyColumns/2 }

// fingerID is which finger types column: one number per finger, since each index finger covers two columns (3 and 4, 5 and 6).
func fingerID(column int) int {
	switch column {
	case 4:
		return 3
	case 5:
		return 6
	}
	return column
}

func hand(left bool) string {
	if left {
		return "izquierda"
	}
	return "derecha"
}

func finger(column int) string {
	if isLeft(column) {
		return fingers[column] + " izquierdo"
	}
	return fingers[column] + " derecho"
}

func keyName(key string) string {
	if key == " " {
		return "«espacio»"
	}
	return "«" + strings.ToUpper(key) + "»"
}

func percent(ratio float64) string { return fmt.Sprintf("%d%%", int(math.Round(ratio*100))) }

// commonSlip is what is typed instead of key most often; empty when nothing was.
func (s *KeyStats) commonSlip(key string) string {
	most, best := "", -1.0
	for typed, n := range s.Slips[key] {
		if n > best || n == best && typed > most {
			most, best = typed, n
		}
	}
	return most
}

// weakKeyTip is why key fails, from what is typed instead most often, and what to do about it.
func (s *KeyStats) weakKeyTip(key string) string {
	instead := s.commonSlip(key)
	if instead == "" {
		return ""
	}
	head := fmt.Sprintf("Fallas %s el %s de las veces", keyName(key), percent(s.Keys[key].rate()))
	lower := strings.ToLower(instead)
	switch {
	case instead == skipped:
		return head + ": te la saltas y escribes la letra siguiente. Tus dedos van por delante; baja el ritmo en esa letra."
	// Keys are lowercased, so a slip equal to the key is a capital that came out lowercase; the other case is the reverse.
	case instead == key:
		return head + " por la mayúscula. Mantén Shift con el meñique de la otra mano hasta soltar la letra."
	case lower == key:
		return head + " por una mayúscula de más. Suelta Shift antes de pulsar la letra."
	case key != "ñ" && lower != "ñ" && fold(lower) == fold(key):
		if fold(key) == key {
			return head + " por un acento de más. Mira si la palabra lo lleva antes de pulsar el acento."
		}
		return head + " por el acento. Pulsa primero el acento y después la vocal, sin correr entre las dos."
	}
	at, ok := placeOf(key)
	other, otherOK := placeOf(instead)
	if !ok || !otherOK {
		return head + ": sueles escribir " + keyName(instead) + ". Practícala despacio hasta que salga sola."
	}
	typed := head + ": escribes " + keyName(instead)
	switch {
	case at.row == other.row && max(at.column, other.column)-min(at.column, other.column) == 1:
		if fingerID(at.column) == fingerID(other.column) {
			return typed + ", la tecla de al lado. Las dos van con el " + finger(at.column) + ": estira solo el dedo hasta " + keyName(key) + " y devuélvelo a su sitio."
		}
		return typed + ", la tecla de al lado. La mano " + hand(isLeft(at.column)) + " se te va hacia la " + hand(other.column < at.column) + "; recoloca los índices en F y J."
	case at.column == other.column:
		return typed + ", el mismo dedo en otra fila. Mueve solo el " + finger(at.column) + " hasta la fila " + rowNames[at.row] + ", sin desplazar la mano."
	case at.row == other.row && at.column+other.column == keyColumns-1:
		return typed + ", la misma posición en la otra mano. " + keyName(key) + " va con el " + finger(at.column) + "."
	}
	return head + ": sueles escribir " + keyName(instead) + ". " + keyName(key) + " va con el " + finger(at.column) + "; practícala despacio hasta que salga sola."
}

// letters gives the keys of a pair and where they sit; false unless both are letters: a pair's cause is in the fingers.
func letters(pair string) (first, key string, a, b place, ok bool) {
	first, key = split(pair)
	a, okA := placeOf(first)
	b, okB := placeOf(key)
	return first, key, a, b, okA && okB
}

// weakPairTip is why the second key of pair fails right after the first one.
func (s *KeyStats) weakPairTip(pair string) string {
	first, key, a, b, ok := letters(pair)
	if !ok {
		return ""
	}
	head := fmt.Sprintf("Fallas %s sobre todo después de %s (el %s de las veces). ", keyName(key), keyName(first), percent(s.Pairs[pair].rate()))
	switch {
	case first == key:
		return head + "Es una letra doble: pulsa dos veces con calma, sin rebotar el dedo."
	case fingerID(a.column) == fingerID(b.column):
		return head + "Las dos van con el " + finger(b.column) + ": ese salto es lento, baja el ritmo ahí."
	case isLeft(a.column) == isLeft(b.column):
		return head + "Las dos van con la mano " + hand(isLeft(b.column)) + ": al pulsar " + keyName(first) + " la mano se mueve y pierde su sitio. Vuelve a la fila central antes de " + keyName(key) + "."
	}
	return head + "Van con manos distintas: no cambies de mano con prisa y mantén los índices en F y J."
}

// slowKeyTip is why key takes longer, from where it sits. Anything that is not a letter gets the head alone.
func (s *KeyStats) slowKeyTip(key string) string {
	head := fmt.Sprintf("Dudas en %s: tardas un %s más que en el resto.", keyName(key), percent(s.KeyTimes[key].mean()/s.overallTime()-1))
	at, ok := placeOf(key)
	switch {
	case !ok:
		return head
	case at.column == 4 || at.column == 5:
		home := "J"
		if isLeft(at.column) {
			home = "F"
		}
		return head + " Es un estiramiento del " + finger(at.column) + ": alarga el dedo sin mover la mano y vuelve a la " + home + "."
	case at.row != 1:
		return head + " Está en la fila " + rowNames[at.row] + ": mueve solo el " + finger(at.column) + " y vuelve a la fila central."
	}
	return head + " Va con el " + finger(at.column) + "; practícala despacio hasta que salga sola."
}

// slowPairTip is why the second key of pair takes longer right after the first one.
func (s *KeyStats) slowPairTip(pair string) string {
	first, key, a, b, ok := letters(pair)
	if !ok || s.KeyTimes[key].Sum <= 0 {
		return ""
	}
	head := fmt.Sprintf("Dudas en %s después de %s: tardas un %s más que en otras %s. ", keyName(key), keyName(first),
		percent(s.PairTimes[pair].mean()/s.KeyTimes[key].mean()-1), keyName(key))
	switch {
	case first == key:
		return head + "Es una letra doble: pulsa dos veces seguidas sin levantar la mano."
	case fingerID(a.column) == fingerID(b.column):
		return head + "Las dos van con el " + finger(b.column) + ": mueve el dedo directo de una a otra, sin volver a la fila central."
	case isLeft(a.column) == isLeft(b.column) && a.row != b.row:
		return head + "Cambias de fila con la mano " + hand(isLeft(b.column)) + ": deja la muñeca quieta y mueve solo los dedos."
	case isLeft(a.column) == isLeft(b.column):
		return head + "Las dos van con la mano " + hand(isLeft(b.column)) + ": encadénalas como un solo gesto."
	}
	return head + "Van con manos distintas: prepara la segunda mano mientras pulsas la primera."
}
