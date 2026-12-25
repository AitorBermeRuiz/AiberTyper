import Foundation
import Observation

@Observable final class Session {
    private(set) var lang: Lang
    private(set) var collection: Collection
    /// Built-in collections, then the ones in `folder`; refreshed when the picker or the Colección menu opens and after an import.
    private(set) var collections = Collection.builtIn
    /// Files in `folder` that could not be used, one message each.
    private(set) var problems: [String] = []
    private(set) var favorites: Set<String>
    let folder: URL
    private(set) var round = Round()
    /// The ghost's reference pace: the recent WPM before the round started, fixed for the round; nil with an empty history.
    private(set) var pace: Double?
    /// The ghost switch in Ajustes, saved as `ghost`; on unless turned off.
    var showsGhost: Bool { didSet { defaults.set(showsGhost, forKey: "ghost") } }
    /// The sliding caret switch in Ajustes, saved as `smoothCaret`; on unless turned off.
    var smoothCaret: Bool { didSet { defaults.set(smoothCaret, forKey: "smoothCaret") } }
    /// The name in the online ranking, saved as `rankingName`: a random `RandomUser-` name until changed; empty means not taking part.
    var rankingName: String { didSet { defaults.set(rankingName, forKey: "rankingName") } }
    /// This Mac's ranking id, nil until the first score is sent.
    var rankingDevice: String? { defaults.string(forKey: "rankingDevice") }
    private let send: (Leaderboard.Score) -> Void
    private(set) var result: RoundResult?
    private(set) var averageBefore: Double?
    /// The finished round beats every saved round of its language (never true on the first one of a language).
    private(set) var isRecord = false
    /// The achievements the finished round earned, in the order of `History.achievements`; empty while it earned none.
    private(set) var newAchievements: [Achievement] = []
    private(set) var note = ""
    /// The finished round took a weak key or pair off the list (`KeyStats.progress`); nil when it did not.
    private(set) var progress: String?
    /// Counts rounds started.
    private(set) var roundNumber = 0
    /// The panel is on screen; the live stats only tick while it is.
    var visible = false
    /// The first-launch welcome line is showing; `endWelcome` turns it off for good.
    private(set) var welcome = false
    /// The label of the global shortcut in force, nil while another app owns it.
    private(set) var shortcut: String?
    /// The label the app asked for, named while another app owns the shortcut.
    private var asked = ""

    private var history: History
    /// What the user gets wrong, learned from every finished round; saved as `stats.json` next to the history.
    private(set) var stats: KeyStats
    private let statsURL: URL
    /// Where `lang`, `pack` and `favorites` are saved.
    private let defaults: UserDefaults

    init(history: History = History(), folder: URL = Collection.folder, defaults: UserDefaults = .standard,
         send: @escaping (Leaderboard.Score) -> Void = Leaderboard.post) {
        self.history = history
        self.send = send
        statsURL = history.url.deletingLastPathComponent().appendingPathComponent("stats.json")
        stats = KeyStats(url: statsURL)
        self.folder = folder
        self.defaults = defaults
        favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
        lang = Lang(rawValue: defaults.string(forKey: "lang") ?? "") ?? .es
        showsGhost = defaults.object(forKey: "ghost") as? Bool ?? true
        smoothCaret = defaults.object(forKey: "smoothCaret") as? Bool ?? true
        // Saved at once, so the random name stays the same and an emptied one is never replaced.
        let name = defaults.string(forKey: "rankingName") ?? "RandomUser-" + UUID().uuidString.prefix(8)
        defaults.set(name, forKey: "rankingName")
        rankingName = name
        collection = .general
        reloadCollections() // switches to the saved collection when it loads
        if roundNumber == 0 { newRound() }
        // First launch only: no rounds yet and the welcome never saved (an update keeps its rounds). An existing
        // history that cannot be read has rounds too, so it gets no welcome either.
        welcome = history.rounds.isEmpty && history.writable && !defaults.bool(forKey: "welcomed")
    }

    /// Records the shortcut after every registration; `active` is false when another app already owns it.
    func setShortcut(_ label: String, active: Bool) {
        asked = label
        shortcut = active ? label : nil
    }

    /// The welcome line: the shortcut the app really holds, or the one to change while another app owns it.
    var welcomeText: String {
        guard let shortcut else {
            return "Aiber Typer vive en la barra de menús. \(asked) está ocupado por otra app: elige otro atajo en Ajustes."
        }
        return "Aiber Typer vive en la barra de menús. Pulsa \(shortcut) desde cualquier app para abrir este panel."
    }

    /// Saves that the welcome will not come back; ending one that is not showing changes nothing.
    func endWelcome() {
        guard welcome else { return }
        welcome = false
        defaults.set(true, forKey: "welcomed")
    }

    func newRound() {
        pace = history.recentWPM
        // First run has no history: assume an average typist (40 wpm).
        let wpm = pace ?? 40
        round = Round(quotes: pickQuotes(from: collection.quotes(lang), chars: charsFor(wpm: wpm, seconds: .random(in: 30...60)),
                                            maxChars: charsFor(wpm: wpm, seconds: 90), weight: stats.weight()))
        result = nil
        isRecord = false
        newAchievements = []
        note = ""
        roundNumber += 1
    }

    func toggleLanguage() {
        lang = lang.toggled
        defaults.set(lang.rawValue, forKey: "lang")
        newRound()
    }

    func choose(_ collection: Collection) {
        self.collection = collection
        picking = false
        defaults.set(collection.id, forKey: "pack")
        newRound()
    }

    /// Rereads `folder`. A chosen collection whose file is gone falls back to General in memory only:
    /// the saved `pack` is kept and comes back once its file loads again.
    func reloadCollections() {
        let loaded = Collection.load(from: folder)
        collections = Collection.builtIn + loaded.collections
        problems = loaded.problems
        let saved = defaults.string(forKey: "pack")
        if saved != collection.id, let wanted = collections.first(where: { $0.id == saved }) {
            collection = wanted
            newRound()
        } else if let fresh = collections.first(where: { $0.id == collection.id }) {
            collection = fresh
        } else {
            collection = .general
            newRound()
        }
    }

    /// Favorites first, each group in its original order.
    var sortedCollections: [Collection] {
        collections.filter { favorites.contains($0.id) } + collections.filter { !favorites.contains($0.id) }
    }

    // Collection picker: a filterable list opened with ⇧Tab.
    private(set) var picking = false
    private(set) var filter = ""
    private(set) var selection = 0

    var matches: [Collection] {
        filter.isEmpty ? sortedCollections : sortedCollections.filter { $0.name.localizedStandardContains(filter) }
    }

    func openPicker() {
        reloadCollections()
        filter = ""
        selection = matches.firstIndex { $0.id == collection.id } ?? 0
        picking = true
    }

    /// Stars or unstars the selected collection, keeping it selected as it moves.
    func toggleFavoritePicked() {
        guard matches.indices.contains(selection) else { return }
        let picked = matches[selection]
        toggleFavorite(picked)
        selection = matches.firstIndex { $0.id == picked.id } ?? 0
    }

    func toggleFavorite(_ collection: Collection) {
        if favorites.remove(collection.id) == nil { favorites.insert(collection.id) }
        defaults.set(Array(favorites), forKey: "favorites")
    }

    func closePicker() { picking = false }

    func movePicker(_ step: Int) {
        selection = max(0, min(selection + step, matches.count - 1))
    }

    /// Adds printable characters to the filter; newlines, control and private-use characters (arrow keys) are dropped.
    func typeInPicker(_ chars: String) {
        let printable = chars.filter { char in
            !char.isNewline && !char.unicodeScalars.contains { [.control, .privateUse].contains($0.properties.generalCategory) }
        }
        guard !printable.isEmpty else { return }
        filter += printable
        selection = 0
    }

    func deleteInPicker() {
        guard !filter.isEmpty else { return }
        filter = String(filter.dropLast())
        selection = 0
    }

    func choosePicked() { chooseMatch(at: selection) }

    /// Chooses the row at `index`, as a mouse click on it does.
    func chooseMatch(at index: Int) {
        guard matches.indices.contains(index) else { return }
        choose(matches[index])
    }

    /// Types into the round and, on the keystroke that completes it, saves the result to the history.
    func type(_ text: String, now: Date = Date()) {
        if !text.isEmpty { endWelcome() } // an empty text is a deletion, not the first keystroke
        guard let s = round.type(text, now: now) else { return }
        let result = RoundResult(date: now, lang: lang, wpm: s.wpm, accuracy: s.accuracy, seconds: s.seconds)
        averageBefore = history.recentWPM
        isRecord = History.record(history.rounds, lang: result.lang).map { s.wpm > $0 } ?? false
        var kept = true
        do {
            try history.add(result)
        } catch {
            note = "No se pudo guardar el historial: \(error.localizedDescription)"
            kept = false // a round the history could not keep earns nothing
        }
        if kept {
            // Both sides come from the history add() just re-read, not the one this session loaded: another instance
            // may have saved rounds, and the achievements they earned, since. Its last round is this one.
            let earned = Set(History.earned(Array(history.rounds.dropLast()), calendar: .current).map { $0.achievement.name })
            newAchievements = History.earned(history.rounds, calendar: .current).map { $0.achievement }.filter { !earned.contains($0.name) }
            if let score = Leaderboard.score(name: rankingName, collection: collection.id, device: rankingDevice ?? UUID().uuidString,
                                             result: result) {
                defaults.set(score.device, forKey: "rankingDevice") // created with the first score sent
                send(score)
            }
        } else {
            newAchievements = []
        }
        // Read again first, like History.add: another instance may have learned a round, or the user copied a file in.
        // A file that cannot be read now is left alone, and this round is learned in memory only.
        let saved = KeyStats.read(statsURL)
        if let saved { stats = saved }
        let statsBefore = stats
        stats.learn(round.strokes)
        progress = stats.progress(since: statsBefore)
        if saved != nil { try? JSONEncoder().encode(stats).write(to: statsURL, options: .atomic) }
        self.result = result
    }

    /// The ghost's fraction of the progress bar at `now`; nil with the switch off, no pace or before the first keystroke.
    func ghost(now: Date = Date()) -> Double? {
        guard showsGhost, let seconds = round.elapsed(now: now) else { return nil }
        return ghostFraction(pace: pace, seconds: seconds, length: round.target.count)
    }

    /// WPM of the last 20 saved rounds, oldest first; after a round it ends with that round.
    var recentWPMs: [Double] { history.rounds.suffix(20).map(\.wpm) }

    /// Every saved round, oldest first (the Historial tab).
    var rounds: [RoundResult] { history.rounds }

    /// Days in a row with a round, in the user's calendar (see `History.streak`).
    func streak(now: Date = Date()) -> Int { History.streak(history.rounds, calendar: .current, now: now) }
    var bestStreak: Int { History.bestStreak(history.rounds, calendar: .current) }
    func roundsToday(now: Date = Date()) -> Int { History.roundsToday(history.rounds, calendar: .current, now: now) }
    /// Rounds per day, keyed by the start of the day in the user's calendar.
    var roundsPerDay: [Date: Int] { History.roundsPerDay(history.rounds, calendar: .current) }
    /// Every achievement, in the order of `History.achievements`, with the date of the round that earned it; nil while
    /// it is not earned yet.
    var achievements: [(achievement: Achievement, date: Date?)] {
        let earned = History.earned(history.rounds, calendar: .current)
        return History.achievements.map { a in (achievement: a, date: earned.first { $0.achievement == a }?.date) }
    }
}
