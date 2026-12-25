package typer

import (
	"encoding/json"
	"math/rand/v2"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
	"unicode"
)

// Settings is the Windows counterpart of the app's UserDefaults keys, saved as JSON next to history.json.
// A missing or unreadable file means defaults.
type Settings struct {
	path           string
	Lang           Lang     `json:"lang,omitempty"`
	CollectionID   string   `json:"pack,omitempty"`
	Favorites      []string `json:"favorites,omitempty"`
	HotKey         *HotKey  `json:"hotKey,omitempty"`
	HideImportHelp bool     `json:"hideImportHelp,omitempty"`
	// Welcomed: the first-launch welcome was shown.
	Welcomed bool `json:"welcomed,omitempty"`
	// Ghost is the ghost switch; on unless turned off.
	Ghost bool `json:"ghost"`
	// SmoothCaret is the sliding caret switch; on unless turned off.
	SmoothCaret bool `json:"smoothCaret"`
	// RankingName is the name in the online ranking; missing or empty, the user does not take part and the app makes
	// no network request.
	RankingName string `json:"rankingName,omitempty"`
	// RankingDevice is this PC's random id in the ranking, created with the first score sent.
	RankingDevice string `json:"rankingDevice,omitempty"`
}

func LoadSettings(path string) *Settings {
	s := &Settings{path: path, Ghost: true, SmoothCaret: true}
	var keys map[string]json.RawMessage
	if data, err := os.ReadFile(path); err == nil && json.Unmarshal(unicodeText(data), &keys) == nil {
		// Each key on its own, like UserDefaults: a bad value falls back to its default and keeps the others.
		setting(keys, "lang", &s.Lang)
		setting(keys, "pack", &s.CollectionID)
		setting(keys, "favorites", &s.Favorites)
		setting(keys, "hotKey", &s.HotKey)
		setting(keys, "hideImportHelp", &s.HideImportHelp)
		setting(keys, "welcomed", &s.Welcomed)
		setting(keys, "ghost", &s.Ghost)
		setting(keys, "smoothCaret", &s.SmoothCaret)
		setting(keys, "rankingName", &s.RankingName)
		setting(keys, "rankingDevice", &s.RankingDevice)
	}
	return s
}

func setting[T any](keys map[string]json.RawMessage, key string, dst *T) {
	var v T
	if raw, ok := keys[key]; ok && json.Unmarshal(raw, &v) == nil {
		*dst = v
	}
}

func (s *Settings) Save() error {
	data, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(s.path), 0o755); err != nil {
		return err
	}
	return writeAtomic(s.path, data)
}

// SavedHotKey is the saved shortcut, or the default when none is saved or the recorder would refuse it.
func (s *Settings) SavedHotKey() HotKey {
	if s.HotKey != nil && HotKeyAllowed(s.HotKey.Mods, s.HotKey.VK) {
		return *s.HotKey
	}
	return StandardHotKey
}

// Session is the app state: the current round, its saved result and record, the collection picker, favorites and history.
type Session struct {
	Lang       Lang
	Collection Collection
	// Collections are the built-in ones, then the ones in Folder; refreshed when the picker or the Colección menu
	// opens and after an import.
	Collections []Collection
	// Problems has one message per file in Folder that could not be used.
	Problems  []string
	Favorites map[string]bool
	Folder    string
	Round     Round
	Result    *RoundResult
	// AverageBefore is the recent WPM before the finished round; HasAverage is false on the first one.
	AverageBefore float64
	HasAverage    bool
	// IsRecord: the finished round beats every saved round of its language (never true on the first one of a language).
	IsRecord bool
	// NewAchievements are the achievements the finished round earned, in the order of Achievements; empty while it
	// earned none.
	NewAchievements []Achievement
	Note            string
	// Stats is what the user gets wrong, learned from every finished round; saved as stats.json next to the history.
	Stats KeyStats
	// Coach is the advice on the finished round: the weak key or pair it took off the list (KeyStats.Progress), or else
	// the first tip; empty when there is neither.
	Coach Advice
	// RoundNumber counts rounds started.
	RoundNumber int
	// Visible: the panel is on screen; the live stats only tick while it is.
	Visible bool
	// SendScore sends a round that counts to the online ranking; nil sends nothing.
	SendScore func(RankingScore)
	// rankingUnsaved: the last write of the ranking name failed.
	rankingUnsaved bool
	// Welcome: the first-launch welcome line is showing; EndWelcome turns it off for good.
	Welcome bool

	// Collection picker: a filterable list opened with Shift+Tab.
	Picking   bool
	Filter    string
	Selection int

	history   *History
	statsPath string
	settings  *Settings
	// pace is the ghost's reference pace: the recent WPM before the round started, fixed for the round; hasPace is
	// false with an empty history.
	pace    float64
	hasPace bool
}

// Advice is a line under the results and its heading.
type Advice struct{ Heading, Text string }

func NewSession(history *History, folder string, settings *Settings) *Session {
	s := &Session{Collections: BuiltIn, Favorites: map[string]bool{}, Folder: folder, history: history, settings: settings, Lang: ES}
	s.statsPath = filepath.Join(filepath.Dir(history.Path), "stats.json")
	s.Stats, _ = LoadKeyStats(s.statsPath) // read again when a round ends
	for _, id := range settings.Favorites {
		s.Favorites[id] = true
	}
	if settings.Lang == EN {
		s.Lang = EN
	}
	s.Collection = General
	s.ReloadCollections() // switches to the saved collection when it loads
	if s.RoundNumber == 0 {
		s.NewRound()
	}
	// First launch only: no rounds yet and the welcome never saved (an update keeps its rounds). An existing history that
	// cannot be read has rounds too, so it gets no welcome either.
	s.Welcome = len(history.Rounds) == 0 && history.writable && !settings.Welcomed
	return s
}

// WelcomeText is the welcome line: the shortcut the app really holds, or the one to change while another app owns it
// (active false).
func WelcomeText(shortcut string, active bool) string {
	const lives = "Aiber Typer vive en la bandeja, junto al reloj o tras la flecha ^. "
	if !active {
		return lives + shortcut + " está ocupado por otra app: elige otro en Ajustes…, en el menú de su icono."
	}
	return lives + "Pulsa " + shortcut + " desde cualquier app para abrir este panel."
}

// EndWelcome saves that the welcome will not come back; ending one that is not showing changes nothing.
func (s *Session) EndWelcome() {
	if !s.Welcome {
		return
	}
	s.Welcome = false
	s.settings.Welcomed = true
	s.save()
}

func (s *Session) save() { s.settings.Save() } // like UserDefaults, a failed write is not reported

func (s *Session) NewRound() {
	s.pace, s.hasPace = s.history.RecentWPM()
	// First run has no history: assume an average typist (40 wpm).
	wpm := s.pace
	if !s.hasPace {
		wpm = 40
	}
	s.Round = NewRound(PickQuotes(s.Collection.Quotes(s.Lang), CharsFor(wpm, 30+rand.Float64()*30), CharsFor(wpm, 90), s.Stats.Weight()))
	s.Result = nil
	s.IsRecord = false
	s.NewAchievements = nil
	s.Note = ""
	s.Coach = Advice{}
	s.RoundNumber++
}

func (s *Session) ToggleLanguage() {
	s.Lang = s.Lang.Toggled()
	s.settings.Lang = s.Lang
	s.save()
	s.NewRound()
}

func (s *Session) Choose(c Collection) {
	s.Collection = c
	s.Picking = false
	s.settings.CollectionID = c.ID
	s.save()
	s.NewRound()
}

func (s *Session) find(id string) (Collection, bool) {
	for _, c := range s.Collections {
		if c.ID == id {
			return c, true
		}
	}
	return Collection{}, false
}

// ReloadCollections rereads Folder. A chosen collection whose file is gone falls back to General in memory only:
// the saved collection is kept and comes back once its file loads again.
func (s *Session) ReloadCollections() {
	loaded, problems := Load(s.Folder)
	s.Collections = append(slices.Clone(BuiltIn), loaded...)
	s.Problems = problems
	saved := s.settings.CollectionID
	if wanted, ok := s.find(saved); saved != s.Collection.ID && ok {
		s.Collection = wanted
		s.NewRound()
	} else if fresh, ok := s.find(s.Collection.ID); ok {
		s.Collection = fresh
	} else {
		s.Collection = General
		s.NewRound()
	}
}

// SortedCollections lists favorites first, each group in its original order.
func (s *Session) SortedCollections() []Collection {
	var favs, rest []Collection
	for _, c := range s.Collections {
		if s.Favorites[c.ID] {
			favs = append(favs, c)
		} else {
			rest = append(rest, c)
		}
	}
	return append(favs, rest...)
}

func (s *Session) Matches() []Collection {
	if s.Filter == "" {
		return s.SortedCollections()
	}
	var m []Collection
	for _, c := range s.SortedCollections() {
		if Contains(c.Name, s.Filter) {
			m = append(m, c)
		}
	}
	return m
}

func (s *Session) OpenPicker() {
	s.ReloadCollections()
	s.Filter = ""
	s.Selection = max(0, slices.IndexFunc(s.Matches(), func(c Collection) bool { return c.ID == s.Collection.ID }))
	s.Picking = true
}

// ToggleFavoritePicked stars or unstars the selected collection, keeping it selected as it moves.
func (s *Session) ToggleFavoritePicked() {
	matches := s.Matches()
	if s.Selection < 0 || s.Selection >= len(matches) {
		return
	}
	picked := matches[s.Selection]
	s.ToggleFavorite(picked.ID)
	s.Selection = max(0, slices.IndexFunc(s.Matches(), func(c Collection) bool { return c.ID == picked.ID }))
}

// ToggleFavorite stars or unstars the collection id.
func (s *Session) ToggleFavorite(id string) {
	if s.Favorites[id] {
		delete(s.Favorites, id)
	} else {
		s.Favorites[id] = true
	}
	s.settings.Favorites = nil
	for id := range s.Favorites {
		s.settings.Favorites = append(s.settings.Favorites, id)
	}
	slices.Sort(s.settings.Favorites)
	s.save()
}

func (s *Session) ClosePicker() { s.Picking = false }

func (s *Session) MovePicker(step int) {
	s.Selection = max(0, min(s.Selection+step, len(s.Matches())-1))
}

// TypeInPicker adds printable characters to the filter; newlines, control and private-use characters are dropped.
func (s *Session) TypeInPicker(chars string) {
	printable := []rune{}
	for _, r := range chars {
		if !unicode.Is(unicode.Cc, r) && !unicode.Is(unicode.Co, r) && r != ' ' && r != ' ' {
			printable = append(printable, r)
		}
	}
	if len(printable) == 0 {
		return
	}
	s.Filter += string(printable)
	s.Selection = 0
}

func (s *Session) DeleteInPicker() {
	if s.Filter == "" {
		return
	}
	r := []rune(s.Filter)
	s.Filter = string(r[:len(r)-1])
	s.Selection = 0
}

func (s *Session) ChoosePicked() { s.ChooseMatch(s.Selection) }

// ChooseMatch chooses the row at index, as a mouse click on it does.
func (s *Session) ChooseMatch(index int) {
	matches := s.Matches()
	if index < 0 || index >= len(matches) {
		return
	}
	s.Choose(matches[index])
}

// Type types into the round and, on the keystroke that completes it, saves the result to the history.
func (s *Session) Type(text string, now time.Time) {
	if text != "" {
		s.EndWelcome()
	}
	score, done := s.Round.Type(text, now)
	if !done {
		return
	}
	result := RoundResult{Date: now, Lang: s.Lang, WPM: score.WPM, Accuracy: score.Accuracy, Seconds: score.Seconds}
	s.AverageBefore, s.HasAverage = s.history.RecentWPM()
	best, found := Record(s.history.Rounds, s.Lang)
	s.IsRecord = found && score.WPM > best
	err := s.history.Add(result)
	if err != nil {
		s.Note = "No se pudo guardar el historial: " + err.Error()
	}
	s.NewAchievements = nil // a round the history could not keep earns nothing
	if err == nil {
		// Both sides come from the history Add just re-read, not the one this session loaded: another instance may have
		// saved rounds, and the achievements they earned, since. Its last round is this one.
		wasEarned := map[string]bool{}
		for _, a := range Earned(s.history.Rounds[:len(s.history.Rounds)-1], time.Local) {
			wasEarned[a.Name] = true
		}
		for _, a := range Earned(s.history.Rounds, time.Local) {
			if !wasEarned[a.Name] {
				s.NewAchievements = append(s.NewAchievements, a.Achievement)
			}
		}
		s.sendScore(result)
	}
	// Read again first, like History.Add: another instance may have learned a round, or the user copied a file in. A file
	// that cannot be read now is left alone, and this round is learned in memory only.
	saved, unreadable := LoadKeyStats(s.statsPath)
	if unreadable == nil {
		s.Stats = saved
	}
	before := s.Stats.tallies()
	s.Stats.Learn(s.Round.Strokes())
	if progress := s.Stats.Progress(&before); progress != "" {
		s.Coach = Advice{"Progreso", progress}
	} else if tips := s.Stats.Tips(); len(tips) > 0 {
		s.Coach = Advice{"Consejo", tips[0]}
	}
	if unreadable == nil {
		s.Stats.Save(s.statsPath) // like the Mac app, a failed write is not reported
	}
	s.Result = &result
}

func (s *Session) sendScore(r RoundResult) {
	device := s.settings.RankingDevice
	if device == "" {
		device = newDeviceID()
	}
	score, ok := NewRankingScore(s.settings.RankingName, s.Collection.ID, device, r)
	if !ok || s.SendScore == nil {
		return
	}
	if s.settings.RankingDevice == "" { // created with the first score sent
		s.settings.RankingDevice = device
		// An id lost at the next start would leave this score on the server as someone else's: send nothing, and let the
		// next round try again.
		if s.settings.Save() != nil {
			s.settings.RankingDevice = ""
			return
		}
	}
	s.SendScore(score)
}

// RankingName is the name in the online ranking; empty means not taking part.
func (s *Session) RankingName() string { return s.settings.RankingName }

// InRanking: the user has typed a name. Without one the app makes no network request at all.
func (s *Session) InRanking() bool { return strings.TrimSpace(s.settings.RankingName) != "" }

// SetRankingName changes the name and saves it. Unlike the other settings a failed write is reported: an emptied name
// still in the file would take part again after a restart. Calling it again with the same name retries that write.
func (s *Session) SetRankingName(name string) error {
	if name == s.settings.RankingName && !s.rankingUnsaved {
		return nil
	}
	s.settings.RankingName = name
	err := s.settings.Save()
	s.rankingUnsaved = err != nil
	return err
}

// RankingDevice is this PC's id in the ranking, empty until the first score is sent.
func (s *Session) RankingDevice() string { return s.settings.RankingDevice }

// ShowsGhost is the ghost switch (Ajustes, "Mostrar tu marca en la barra de progreso").
func (s *Session) ShowsGhost() bool { return s.settings.Ghost }

func (s *Session) ToggleGhost() {
	s.settings.Ghost = !s.settings.Ghost
	s.save()
}

// SmoothCaret is the sliding caret switch (the tray menu's "Cursor que se desliza").
func (s *Session) SmoothCaret() bool { return s.settings.SmoothCaret }

func (s *Session) ToggleSmoothCaret() {
	s.settings.SmoothCaret = !s.settings.SmoothCaret
	s.save()
}

// Ghost is the ghost's fraction of the progress bar at now; false with the switch off, no pace or before the first
// keystroke.
func (s *Session) Ghost(now time.Time) (float64, bool) {
	seconds, started := s.Round.Elapsed(now)
	if !s.settings.Ghost || !started {
		return 0, false
	}
	return GhostFraction(s.pace, s.hasPace, seconds, len(s.Round.Target))
}

// GhostSliding is Ghost for a mark that moves on every frame: it does not wait for the next whole character.
func (s *Session) GhostSliding(now time.Time) (float64, bool) {
	if _, ok := s.Ghost(now); !ok {
		return 0, false
	}
	seconds, _ := s.Round.Elapsed(now)
	return min(1, s.ghostSpeed()*seconds), true
}

// GhostPeriod is the time the ghost takes to move by a fraction of the progress bar. Call it only while there is a ghost.
func (s *Session) GhostPeriod(fraction float64) time.Duration {
	return time.Duration(fraction / s.ghostSpeed() * float64(time.Second))
}

// ghostSpeed is the fraction of the progress bar the ghost covers in a second.
func (s *Session) ghostSpeed() float64 { return s.pace * 5 / 60 / float64(len(s.Round.Target)) }

// RecentWPMs are the WPM of the last 20 saved rounds, oldest first; after a round it ends with that round.
func (s *Session) RecentWPMs() []float64 {
	rounds := s.history.Rounds[max(0, len(s.history.Rounds)-20):]
	w := make([]float64, len(rounds))
	for i, r := range rounds {
		w[i] = r.WPM
	}
	return w
}

// Streak is the days in a row with a round in the local time zone (see the package func Streak).
func (s *Session) Streak(now time.Time) int { return Streak(s.history.Rounds, time.Local, now) }

// RoundsToday is the number of saved rounds on the local day of now.
func (s *Session) RoundsToday(now time.Time) int {
	return RoundsToday(s.history.Rounds, time.Local, now)
}

// Rounds are the saved rounds, oldest first; read only.
func (s *Session) Rounds() []RoundResult { return s.history.Rounds }

// BestStreak is the longest run of days with a round in the local time zone (see the package func BestStreak).
func (s *Session) BestStreak() int { return BestStreak(s.history.Rounds, time.Local) }

// Achievements are every achievement, in the order of the package's Achievements, with the date of the round that
// earned it; the zero time while it is not earned yet.
func (s *Session) Achievements() []EarnedAchievement {
	dates := map[string]time.Time{}
	for _, a := range Earned(s.history.Rounds, time.Local) {
		dates[a.Name] = a.Date
	}
	list := make([]EarnedAchievement, len(Achievements))
	for i, a := range Achievements {
		list[i] = EarnedAchievement{a, dates[a.Name]}
	}
	return list
}
