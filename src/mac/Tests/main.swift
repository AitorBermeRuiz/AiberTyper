// Self-check for the typing logic. These Command Line Tools lack swift-testing's macro plugin,
// so run it with ./test.sh instead of `swift test`.
import AppKit
import Carbon
import SwiftUI

var suites: [String] = []
/// A settings store of its own, so no Session sees another one's language, collection or favorites.
func freshDefaults() -> UserDefaults {
    let name = "aibertyper.selfcheck.\(UUID().uuidString)"
    suites.append(name)
    let defaults = UserDefaults(suiteName: name)!
    defaults.set("", forKey: "rankingName") // test rounds never reach the real ranking
    return defaults
}

func tempDir() -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

extension Session {
    /// Starts a round whose text is exactly `text`: a one-quote collection always yields that quote.
    func practice(_ text: String) { choose(Collection(id: "test", name: "Test", es: [Quote(text: text)], en: [Quote(text: text)])) }
}

let t0 = Date()

// Round score: WPM from correct characters, accuracy from keystrokes; the completing keystroke returns it once.
var scored = Round(quotes: [Quote(text: "hola mundo")])
assert(scored.type("hola mund", now: t0) == nil, "not complete yet")
let s = scored.type("hola mundx", now: t0.addingTimeInterval(6))!
assert(abs(s.wpm - 18) < 0.001 && abs(s.accuracy - 0.9) < 0.001 && s.seconds == 6, "score \(s)") // 9 correct chars / 5 / 0.1 min
assert(scored.type("hola mundo", now: t0.addingTimeInterval(7)) == nil && scored.typed == "hola mundx", "typing after the end is ignored")

// Round counts corrected errors: a deleted wrong keystroke still costs accuracy.
var corrected = Round(quotes: [Quote(text: "añ")])
assert(corrected.live(now: t0) == nil, "no live stats before the first keystroke")
corrected.type("x", now: t0)
corrected.type("", now: t0)
corrected.type("a", now: t0)
let live = corrected.live(now: t0.addingTimeInterval(6))!
assert(abs(live.wpm - 2) < 0.001 && abs(live.accuracy - 0.5) < 0.001, "live \(live)") // 1 correct char in 0.1 min; 1 of 2 keystrokes wrong
let done = corrected.type("añ", now: t0.addingTimeInterval(1))!
assert(abs(done.accuracy - 2.0 / 3) < 0.001 && corrected.correct == 2 && corrected.errors == 1, "corrected \(done) \(corrected.errors)")

// A dead key (´ then á at the same length) is re-scored, and the round waits for the composed letter.
var accent = Round(quotes: [Quote(text: "á")])
assert(accent.type("´", now: t0) == nil, "pending accent does not finish")
let composed = accent.type("á", now: t0.addingTimeInterval(1))
assert(composed?.accuracy == 1 && accent.errors == 0, "composed \(String(describing: composed)) errors \(accent.errors)")

// NFD and NFC spellings compare equal, one character each.
var nfd = Round(quotes: [Quote(text: "man\u{0303}ana")])
nfd.type("mañana", now: t0)
assert(nfd.correct == 6 && nfd.errors == 0, "nfd \(nfd.correct) \(nfd.errors)")
assert(wrapLines(nfd.target, width: 10) == [0..<6])

// The source follows the quote under the cursor.
var sourced = Round(quotes: Array(Collection.stoic.es.prefix(2)))
assert(sourced.source == sourced.quotes[0].source, "first source")
sourced.type(String(sourced.target.prefix(sourced.quotes[0].text.count + 1)), now: t0)
assert(sourced.source == sourced.quotes[1].source, "second source")

// pickQuotes takes whole quotes until the joined text is long enough.
let four = ["aaaa", "bbbb", "cccc"].map { Quote(text: $0) }
let picked = pickQuotes(from: four, chars: 6, maxChars: .max).map(\.text)
assert(picked.joined(separator: " ").count == 9, "picked \(picked)") // two quotes and a space
// maxChars skips quotes that would overflow it, but never leaves the round empty.
let long = String(repeating: "x", count: 20)
// Quotes that fit come first: the oversize one is used only when nothing else fits.
for _ in 0..<50 {
    let capped = pickQuotes(from: four + [Quote(text: long)], chars: 12, maxChars: 14).map(\.text)
    assert(capped.sorted() == ["aaaa", "bbbb", "cccc"], "capped \(capped)")
}
assert(pickQuotes(from: [Quote(text: long)], chars: 12, maxChars: 14).map(\.text) == [long], "only long")

// Built-in collections: >=30 distinct quotes per language (25...300 chars, normalized, no wide chars),
// with a non-empty source on every collection except General, and rounds within 30...90s at 40 wpm.
struct RawCollection: Encodable { var name: String; var quotes: [Quote] }
assert(Set(Collection.builtIn.map(\.id)).count == Collection.builtIn.count && Collection.builtIn.allSatisfy { !$0.id.hasPrefix("file:") })
for c in Collection.builtIn {
    let minCount = c.id == "general" ? 100 : (c.id == "stoic" ? 40 : 30)
    assert(c.es.count == c.en.count, "\(c.id) es/en count mismatch (\(c.es.count) vs \(c.en.count))")
    for lang in [Lang.es, .en] {
        let quotes = c.quotes(lang)
        let texts = quotes.map(\.text)
        let reparsed = try! Collection.parse(JSONEncoder().encode(RawCollection(name: c.name, quotes: quotes)), id: c.id)
        assert(quotes.count >= minCount && Set(texts).count == quotes.count, "\(c.id) \(lang) count/unique")
        assert(reparsed.skipped == 0 && reparsed.collection.es == quotes, "\(c.id) \(lang) normalized/maxChars/noWide")
        assert(quotes.allSatisfy { $0.text.count >= 25 }, "\(c.id) \(lang) min 25 chars")
        if c.id != "general" {
            assert(quotes.allSatisfy { !($0.source?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }, "\(c.id) \(lang) source")
        }
        for _ in 0..<20 {
            let round = pickQuotes(from: quotes, chars: charsFor(wpm: 40, seconds: .random(in: 30...60)), maxChars: Collection.maxChars)
            let len = round.map(\.text).joined(separator: " ").count
            assert((charsFor(wpm: 40, seconds: 30)...Collection.maxChars).contains(len), "\(c.id) \(lang) round \(len)")
        }
    }
}

// wrapLines breaks after spaces, keeps trailing spaces, and hard-breaks words longer than a line.
assert(wrapLines("aaa bbb ccc", width: 7) == [0..<8, 8..<11])
assert(wrapLines("aaaaaaaaaa", width: 4) == [0..<4, 4..<8, 8..<10])
assert(wrapLines("ab", width: 7) == [0..<2])

// markRuns: one run per stretch of characters drawn alike, limited to the line's range.
let runs = markRuns(Array("abcdefgh"), typed: Array("abXdY"), in: 1..<8)
assert(runs.map(\.range) == [1..<2, 2..<3, 3..<4, 4..<5, 5..<6, 6..<8] && runs.map(\.mark) == [.correct, .wrong, .correct, .wrong, .cursor, .pending], "\(runs)")
assert(markRuns(Array("abcd"), typed: Array("abcd"), in: 0..<4).map(\.mark) == [.correct], "finished round: no cursor")
assert(markRuns(Array("abcd"), typed: [], in: 2..<4).map(\.mark) == [.pending], "untouched line")
assert(markRuns(Array("abcd"), typed: Array("xy"), in: 0..<4).map(\.range) == [0..<2, 2..<3, 3..<4], "errors merge")

// lineWindow: three sharp lines, one dimmed on each side, the rest hidden.
let six = (0..<6).map { $0 * 10..<($0 + 1) * 10 }
let l0 = lineWindow(six, cursor: 0)
assert(l0.before == nil && l0.focus == 0..<3 && l0.after == 3, "start \(l0)")
let l3 = lineWindow(six, cursor: 35) // on the fourth line
assert(l3.before == 1 && l3.focus == 2..<5 && l3.after == 5, "middle \(l3)")
let l5 = lineWindow(six, cursor: 60) // end of text
assert(l5.before == 2 && l5.focus == 3..<6 && l5.after == nil, "end \(l5)")
let two = lineWindow([0..<5, 5..<9], cursor: 6)
assert(two.before == nil && two.focus == 0..<2 && two.after == nil, "short \(two)")

// Streak, best streak and rounds per day, in a calendar with real daylight-saving changes (Madrid).
var madrid = Calendar(identifier: .gregorian)
madrid.timeZone = TimeZone(identifier: "Europe/Madrid")!
func at(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    madrid.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}
func played(_ dates: [Date]) -> [RoundResult] { dates.map { RoundResult(date: $0, lang: .es, wpm: 40, accuracy: 1, seconds: 30) } }
// 30 Nov 2026 is a Monday.
let mon = at(11, 30), tue = at(12, 1), wed = at(12, 2), thu = at(12, 3), fri = at(12, 4)
for (dates, now, streak, best) in [
    ([mon, tue, wed], wed, 3, 3),
    ([mon, tue], at(12, 2, 9), 2, 2), // today has no round yet: counted from yesterday
    ([mon], wed, 0, 1),
    ([at(11, 30, 23, 59), at(12, 1, 0, 1)], tue, 2, 2),
    ([mon, tue, thu, fri], fri, 2, 2),
    ([fri], fri, 1, 1),
    ([], fri, 0, 0),
    ([at(11, 2), at(11, 3), at(11, 4), at(11, 5), thu, fri], fri, 2, 4),
    ([at(3, 28, 23, 30), at(3, 29, 23, 30), at(3, 30, 0, 30)], at(3, 30, 10), 3, 3), // 29 March is 23 hours long
    ([at(10, 24, 0, 30), at(10, 25, 23, 30), at(10, 26, 0, 30)], at(10, 26, 10), 3, 3), // 25 October is 25 hours long
] as [([Date], Date, Int, Int)] {
    let rounds = played(dates)
    assert(History.streak(rounds, calendar: madrid, now: now) == streak, "streak \(dates) at \(now): \(History.streak(rounds, calendar: madrid, now: now))")
    assert(History.bestStreak(rounds, calendar: madrid) == best, "best \(dates): \(History.bestStreak(rounds, calendar: madrid))")
}
let busy = played([at(12, 3, 23, 59), at(12, 4, 0, 1), at(12, 4, 9), at(12, 4, 23, 59), at(12, 5, 0, 0)])
assert(History.roundsToday(busy, calendar: madrid, now: fri) == 3, "rounds today")
assert(History.roundsToday(busy, calendar: madrid, now: at(12, 6)) == 0, "no rounds today")
assert(History.roundsPerDay(busy, calendar: madrid) == [at(12, 3, 0): 1, at(12, 4, 0): 3, at(12, 5, 0): 1], "per day \(History.roundsPerDay(busy, calendar: madrid))")
assert(History.roundsPerDay(played([at(3, 29, 0, 30), at(3, 29, 23, 30)]), calendar: madrid) == [at(3, 29, 0): 2], "per day across spring forward")
assert(dailyGoal == 3)

// Achievements: a pure function of the history, each with the date of the round that earned it; nothing is stored.
func earnedNames(_ rounds: [RoundResult]) -> [String] { History.earned(rounds, calendar: madrid).map { $0.achievement.name } }
func earnedOn(_ rounds: [RoundResult], _ name: String) -> Date? {
    History.earned(rounds, calendar: madrid).first { $0.achievement.name == name }?.date
}
func roundsOn(_ dates: [Date], lang: Lang = .es, wpm: Double = 40, accuracy: Double = 0.95) -> [RoundResult] {
    dates.map { RoundResult(date: $0, lang: lang, wpm: wpm, accuracy: accuracy, seconds: 30) }
}
func playedOn(_ offset: Int) -> Date { madrid.date(byAdding: .day, value: offset, to: mon)! }
func daily(_ count: Int) -> [RoundResult] { roundsOn((0..<count).map(playedOn)) }
func sameDay(_ count: Int) -> [RoundResult] { roundsOn(Array(repeating: mon, count: count)) }

assert(History.achievements.map(\.name) == ["Primera ronda", "100 rondas", "500 rondas", "1000 rondas", "Sin errores", "50 ppm",
    "60 ppm", "80 ppm", "100 ppm", "Bilingüe", "Racha de 7 días", "Racha de 30 días"], "S6 order \(History.achievements.map(\.name))")
assert(Set(History.achievements.map(\.name)).count == History.achievements.count
    && History.achievements.allSatisfy { !$0.rule.isEmpty }, "names and rules \(History.achievements)")
assert(earnedNames([]).isEmpty, "no rounds, no achievements")
assert(earnedNames(sameDay(1)) == ["Primera ronda"] && earnedOn(sameDay(1), "Primera ronda") == mon, "1 round")
assert(earnedNames(sameDay(99)) == ["Primera ronda"], "99 rounds")
assert(earnedNames(sameDay(100)) == ["Primera ronda", "100 rondas"] && earnedOn(sameDay(100), "100 rondas") == mon, "100 rounds")
assert(earnedNames(sameDay(499)).last == "100 rondas", "499 rounds")
assert(earnedNames(sameDay(500)).last == "500 rondas" && earnedOn(sameDay(500), "500 rondas") == mon, "500 rounds")
assert(earnedNames(sameDay(1000)).suffix(2) == ["500 rondas", "1000 rondas"] && earnedOn(sameDay(1000), "1000 rondas") == mon,
       "1000 rounds")
// Sin errores needs a round with no wrong keystroke at all.
assert(!earnedNames(roundsOn([mon], accuracy: 0.999)).contains("Sin errores"), "one wrong keystroke is no Sin errores")
assert(earnedNames(roundsOn([mon], accuracy: 1)) == ["Primera ronda", "Sin errores"]
    && earnedOn(roundsOn([mon], accuracy: 1), "Sin errores") == mon, "100 % accuracy")
// The WPM achievements compare the WPM as the app shows it, rounded to a whole number.
for (wpm, names) in [(49.4, ["Primera ronda"]), (49.5, ["Primera ronda", "50 ppm"]), (50, ["Primera ronda", "50 ppm"]),
                     (59.5, ["Primera ronda", "50 ppm", "60 ppm"]), (100, ["Primera ronda", "50 ppm", "60 ppm", "80 ppm", "100 ppm"])] {
    assert(earnedNames(roundsOn([mon], wpm: wpm)) == names, "\(wpm) ppm: \(earnedNames(roundsOn([mon], wpm: wpm)))")
}
// Bilingüe needs a round in each language; its date is the first round in the second one.
assert(!earnedNames(roundsOn([mon])).contains("Bilingüe"), "one language")
// A ppm achievement takes the date of the round that reaches it.
let fasterLater = roundsOn([mon]) + roundsOn([tue], wpm: 55) + roundsOn([wed], wpm: 100)
assert(earnedOn(fasterLater, "50 ppm") == tue && earnedOn(fasterLater, "100 ppm") == wed, "ppm dates")
let bilingual = roundsOn([mon]) + roundsOn([tue], lang: .en)
assert(earnedOn(bilingual, "Bilingüe") == tue, "the round in the other language earns it")
// The streaks use the calendar days of History.bestStreak, stepped by the calendar.
assert(!earnedNames(daily(6)).contains("Racha de 7 días"), "6 days")
assert(earnedOn(daily(7), "Racha de 7 días") == playedOn(6), "the 7th day earns it")
assert(!earnedNames(daily(29)).contains("Racha de 30 días") && earnedOn(daily(30), "Racha de 30 días") == playedOn(29), "30 days")
let spring = (0..<7).map { at(3, 25 + $0) } // 29 March 2026 is 23 hours long
assert(earnedOn(roundsOn(spring), "Racha de 7 días") == at(3, 31), "a 7-day run across the daylight-saving change")
let twoThatDay = roundsOn((0..<6).map { at(3, 25 + $0) }) + roundsOn([at(3, 31, 9), at(3, 31, 20)])
assert(earnedOn(twoThatDay, "Racha de 7 días") == at(3, 31, 9), "the first round of the day that completes the run")
let broken = roundsOn((0..<4).map { at(3, 20 + $0) }) + roundsOn((0..<7).map { at(4, 1 + $0) })
assert(earnedOn(broken, "Racha de 7 días") == at(4, 7), "a gap breaks the run")
// Days that arrive out of order join the runs on both sides: 2-4 and 6-8, then 5.
let outOfOrder = roundsOn((0..<3).map { at(3, 2 + $0) }) + roundsOn((0..<3).map { at(3, 6 + $0) }) + roundsOn([at(3, 5)])
assert(earnedOn(outOfOrder, "Racha de 7 días") == at(3, 5), "a day that joins two runs of 3")

// Session saves the finished round with its language.
let historyURL = tempDir().appendingPathComponent("history.json")
let session = Session(history: History(url: historyURL), folder: tempDir(), defaults: freshDefaults())
session.practice("añ")
session.type("a", now: t0)
session.type("añ", now: t0.addingTimeInterval(1))
assert(session.result?.wpm == 24 && session.result?.lang == session.lang, "result \(String(describing: session.result))")
assert(History(url: historyURL).rounds.map(\.wpm) == [24], "saved")
let savedAt = t0.addingTimeInterval(1)
assert(session.streak(now: savedAt) == 1 && session.bestStreak == 1 && session.roundsToday(now: savedAt) == 1, "the saved round counts today")
assert(session.roundsPerDay == [Calendar.current.startOfDay(for: savedAt): 1], "rounds per day \(session.roundsPerDay)")
assert(!session.isRecord, "no record on the very first round")

// A round is a record only when it beats every saved round of its language (the first one was 24 wpm, in Spanish).
func finishedRound(seconds: Double) -> Session {
    let s = Session(history: History(url: historyURL), folder: tempDir(), defaults: freshDefaults())
    s.practice("ab")
    s.type("a", now: t0)
    s.type("ab", now: t0.addingTimeInterval(seconds))
    return s
}
assert(finishedRound(seconds: 0.5).isRecord, "48 wpm beats 24")
assert(!finishedRound(seconds: 2).isRecord, "12 wpm is below the best")

// The record is per language: the best WPM of that language, nil while it has no rounds.
let table = [RoundResult(date: t0, lang: .es, wpm: 60, accuracy: 1, seconds: 30),
             RoundResult(date: t0, lang: .es, wpm: 72, accuracy: 1, seconds: 30),
             RoundResult(date: t0, lang: .en, wpm: 40, accuracy: 1, seconds: 30)]
assert(History.record(table, lang: .es) == 72 && History.record(table, lang: .en) == 40, "record per language")
assert(History.record(Array(table.prefix(2)), lang: .en) == nil, "no round in English, no record")
assert(History.record([], lang: .es) == nil, "no history, no record")

/// A history of its own holding `seed`, so a session starts from exactly those rounds.
func seeded(_ seed: [(Lang, Double)]) -> History {
    var history = History(url: tempDir().appendingPathComponent("history.json"))
    for (lang, wpm) in seed { try! history.add(RoundResult(date: t0, lang: lang, wpm: wpm, accuracy: 1, seconds: 30)) }
    return history
}
/// Saves a round of "ab" over `seconds` (two correct characters) in `lang`, on a history holding `seed`.
func recordRound(_ seed: [(Lang, Double)], lang: Lang = .es, seconds: Double = 0.5) -> Session {
    let session = Session(history: seeded(seed), folder: tempDir(), defaults: freshDefaults())
    if session.lang != lang { session.toggleLanguage() }
    session.practice("ab")
    session.type("a", now: t0)
    session.type("ab", now: t0.addingTimeInterval(seconds))
    return session
}
// The table of S1: the round only has to beat the rounds of its own language.
let before = [(Lang.es, 60.0), (.es, 72), (.en, 40)]
let inSpanish = recordRound(before)
assert(recordRound(before, lang: .en).isRecord, "beats the 40 of English, whatever the Spanish rounds say")
assert(!inSpanish.isRecord, "\(inSpanish.result!.wpm) does not beat 72 in Spanish")
assert(!recordRound([(.es, 60), (.es, 72)], lang: .en).isRecord, "the first round in English is no record")
assert(!recordRound([(.es, inSpanish.result!.wpm)]).isRecord, "\(inSpanish.result!.wpm) does not beat itself: it must be greater")

// Session exposes the achievements the finished round earned, like the record, and resets them with it.
/// A finished round of "ab" over `seconds` on `history`: two correct characters.
func achievementRound(_ history: History, seconds: Double = 0.5) -> Session {
    let session = Session(history: history, folder: tempDir(), defaults: freshDefaults())
    session.practice("ab")
    session.type("a", now: t0)
    session.type("ab", now: t0.addingTimeInterval(seconds))
    return session
}
let firstURL = tempDir().appendingPathComponent("history.json")
let firstSession = achievementRound(History(url: firstURL)) // 48 wpm
assert(firstSession.newAchievements.map(\.name) == ["Primera ronda", "Sin errores"], "a first round: \(firstSession.newAchievements)")
let secondSession = achievementRound(History(url: firstURL), seconds: 0.4) // 60 wpm
assert(secondSession.newAchievements.map(\.name) == ["50 ppm", "60 ppm"], "only what is new: \(secondSession.newAchievements)")
secondSession.newRound()
assert(secondSession.newAchievements.isEmpty, "a new round resets the tag")
// A round the history could not save earns nothing.
let unsavedURL = tempDir().appendingPathComponent("history.json")
try! Data("not json".utf8).write(to: unsavedURL)
let unsaved = achievementRound(History(url: unsavedURL))
assert(unsaved.newAchievements.isEmpty && !unsaved.note.isEmpty, "unsaved round, no achievements: \(unsaved.newAchievements)")
assert((try! String(contentsOf: unsavedURL, encoding: .utf8)) == "not json", "unsaved history kept in place")
// Another instance saves a round while this one runs: the achievements are compared against the refreshed history, so
// only what this round itself earns is announced.
let twoInstanceURL = tempDir().appendingPathComponent("history.json")
var otherInstance = History(url: twoInstanceURL)
for _ in 0..<4 { try! otherInstance.add(RoundResult(date: t0, lang: .es, wpm: 20, accuracy: 0.9, seconds: 30)) }
let stale = Session(history: History(url: twoInstanceURL), folder: tempDir(), defaults: freshDefaults())
try! otherInstance.add(RoundResult(date: t0, lang: .es, wpm: 100, accuracy: 1, seconds: 30)) // the perfect round of the other one
stale.practice("ab")
stale.type("a", now: t0)
stale.type("ax", now: t0.addingTimeInterval(3)) // 4 wpm, one error: nothing of its own
assert(stale.newAchievements.isEmpty, "the other instance's round earns nothing here: \(stale.newAchievements.map(\.name))")
assert(History(url: twoInstanceURL).rounds.count == 6, "both instances' rounds kept")

// The Historial list: every achievement in order, each with the date of the round that earned it, nil while it is not.
let listed = Session(history: seeded([(.es, 48)]), folder: tempDir(), defaults: freshDefaults())
assert(listed.achievements.map(\.achievement.name) == History.achievements.map(\.name), "the whole list: \(listed.achievements)")
assert(listed.achievements.compactMap { $0.date == nil ? nil : $0.achievement.name } == ["Primera ronda", "Sin errores"],
       "only the earned ones have a date: \(listed.achievements)")
assert(listed.achievements.first { $0.achievement.name == "Sin errores" }?.date == t0, "the date of the round that earned it")
let noRounds = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: freshDefaults())
assert(noRounds.achievements.count == History.achievements.count && noRounds.achievements.allSatisfy { $0.date == nil },
       "nothing earned on an empty history: \(noRounds.achievements)")

// A history file corrupt at launch is read-only: add() throws (so the note shows) and the file stays as it is.
let dir = tempDir()
let corrupt = dir.appendingPathComponent("history.json")
try! Data("not json".utf8).write(to: corrupt)
var history = History(url: corrupt)
var corruptThrew = false
do { try history.add(RoundResult(date: Date(), lang: .es, wpm: 50, accuracy: 1, seconds: 40)) } catch { corruptThrew = true }
assert(corruptThrew && (try! String(contentsOf: corrupt, encoding: .utf8)) == "not json"
    && (try! FileManager.default.contentsOfDirectory(atPath: dir.path)) == ["history.json"], "corrupt history kept in place")

// A round with values the app never writes (a hand edit, a synced file: 1e300) counts as corrupt too: the history is
// read-only and kept in place, instead of trapping in Int() when the next round is sized.
let outOfRange = tempDir().appendingPathComponent("history.json")
let hugeJSON = #"[{"date": "2026-10-25T20:08:58Z", "lang": "es", "wpm": 1e300, "accuracy": 1, "seconds": 30}]"#
try! Data(hugeJSON.utf8).write(to: outOfRange)
var hugeHistory = History(url: outOfRange)
assert(hugeHistory.rounds.isEmpty && hugeHistory.recentWPM == nil, "out-of-range history ignored")
var hugeThrew = false
do { try hugeHistory.add(RoundResult(date: Date(), lang: .es, wpm: 50, accuracy: 1, seconds: 40)) } catch { hugeThrew = true }
assert(hugeThrew && (try! String(contentsOf: outOfRange, encoding: .utf8)) == hugeJSON, "out-of-range history kept in place")

// A history that cannot be read is read-only: add() throws (so the note shows) and touches nothing.
let unreadable = tempDir()
var readOnly = History(url: unreadable)
var threw = false
do { try readOnly.add(RoundResult(date: Date(), lang: .es, wpm: 50, accuracy: 1, seconds: 40)) } catch { threw = true }
assert(threw && readOnly.rounds.count == 1, "read-only history throws")
assert(try! FileManager.default.contentsOfDirectory(atPath: unreadable.path).isEmpty, "directory untouched")
// A file without read permission is kept, not replaced by the new round.
let lockedURL = tempDir().appendingPathComponent("history.json")
var lockedSetup = History(url: lockedURL)
try! lockedSetup.add(RoundResult(date: Date(), lang: .es, wpm: 30, accuracy: 1, seconds: 40))
try! FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: lockedURL.path)
var locked = History(url: lockedURL)
threw = false
do { try locked.add(RoundResult(date: Date(), lang: .es, wpm: 50, accuracy: 1, seconds: 40)) } catch { threw = true }
try! FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: lockedURL.path)
assert(threw && History(url: lockedURL).rounds.map(\.wpm) == [30], "unreadable history kept")

// Two app instances on one file keep each other's rounds.
let sharedURL = tempDir().appendingPathComponent("history.json")
var first = History(url: sharedURL)
var secondInstance = History(url: sharedURL)
try! first.add(RoundResult(date: Date(), lang: .es, wpm: 30, accuracy: 1, seconds: 40))
try! secondInstance.add(RoundResult(date: Date(), lang: .es, wpm: 40, accuracy: 1, seconds: 40))
assert(History(url: sharedURL).rounds.count == 2, "shared \(History(url: sharedURL).rounds.count)")

// recentWPM: the mean of the last 10 rounds; nil with no history.
var recent = History(url: tempDir().appendingPathComponent("history.json"))
assert(recent.recentWPM == nil)
try! recent.add(RoundResult(date: Date(), lang: .es, wpm: 0, accuracy: 1, seconds: 40))
for _ in 0..<10 { try! recent.add(RoundResult(date: Date(), lang: .es, wpm: 50, accuracy: 1, seconds: 40)) }
assert(recent.recentWPM == 50, "recentWPM \(String(describing: recent.recentWPM))")


// recentWPMs: the last 20 saved rounds, oldest first, ending with the round just finished.
let chartURL = tempDir().appendingPathComponent("history.json")
var chartHistory = History(url: chartURL)
for i in 0..<25 { try! chartHistory.add(RoundResult(date: Date(), lang: .es, wpm: Double(i), accuracy: 1, seconds: 30)) }
let chart = Session(history: chartHistory, folder: tempDir(), defaults: freshDefaults())
chart.practice("ab")
chart.type("a", now: t0)
chart.type("ab", now: t0.addingTimeInterval(6))
assert(chart.recentWPMs.count == 20 && chart.recentWPMs.first == 6 && chart.recentWPMs.last == chart.result?.wpm, "chart \(chart.recentWPMs)")

// toggleLanguage flips the language and starts a fresh round.
let toggled = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: freshDefaults())
let langBefore = toggled.lang, roundBefore = toggled.roundNumber
toggled.type("x", now: t0)
toggled.toggleLanguage()
assert(toggled.lang == langBefore.toggled && toggled.roundNumber == roundBefore + 1 && toggled.round.typed.isEmpty, "toggle")
toggled.toggleLanguage()

// Settings window: a click on a collection's star toggles it as favorite, saved like ⌃F in the picker.
let starDefaults = freshDefaults()
let starred = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: starDefaults)
starred.toggleFavorite(Collection.cinema)
assert(starred.favorites == ["cinema"] && starred.sortedCollections.first?.id == "cinema", "star \(starred.favorites)")
assert(starDefaults.stringArray(forKey: "favorites") == ["cinema"], "star saved")
starred.toggleFavorite(Collection.cinema)
assert(starred.favorites.isEmpty && starDefaults.stringArray(forKey: "favorites") == [], "unstar")

// Settings window: the Historial tab reads every saved round, including the one just finished.
assert(chart.rounds.count == 26 && chart.rounds.last == chart.result, "rounds \(chart.rounds.count)")

// A round never passes 90 seconds at the recent WPM.
var slowHistory = History(url: tempDir().appendingPathComponent("history.json"))
try! slowHistory.add(RoundResult(date: Date(), lang: .es, wpm: 20, accuracy: 1, seconds: 40))
let slow = Session(history: slowHistory, folder: tempDir(), defaults: freshDefaults())
for c in Collection.builtIn {
    slow.choose(c)
    for _ in 0..<20 {
        slow.newRound()
        assert(slow.round.target.count <= charsFor(wpm: 20, seconds: 90), "round \(c.id) \(slow.round.target.count)")
    }
}

// Picker: every letter filters (accent- and case-insensitive), moving is clamped, ⏎ chooses.
let picker = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: freshDefaults())
picker.choose(.general)
picker.openPicker()
assert(picker.picking && picker.selection == 0)
picker.movePicker(-1)
assert(picker.selection == 0, "stops at the top")
for _ in 0..<(Collection.builtIn.count + 1) { picker.movePicker(1) }
assert(picker.selection == Collection.builtIn.count - 1, "stops at the bottom")
picker.typeInPicker("j")
assert(picker.filter == "j" && picker.selection == 0, "j types into the filter")
picker.deleteInPicker()
picker.typeInPicker("E")
picker.typeInPicker("s")
picker.typeInPicker("t")
assert(picker.matches.map(\.id) == ["stoic"] && picker.selection == 0, "filter \(picker.matches.map(\.id))")
picker.typeInPicker("k")
assert(picker.filter == "Estk" && picker.matches.isEmpty, "k types into the filter")
picker.choosePicked()
assert(picker.picking && picker.collection.id == "general", "nothing to choose keeps the picker open")
picker.deleteInPicker()
picker.choosePicked()
assert(!picker.picking && picker.collection.id == "stoic" && picker.round.quotes.allSatisfy { $0.source != nil }, "chose stoic")
picker.openPicker()
assert(picker.selection == 1, "opens on the current collection")
picker.deleteInPicker()
assert(picker.selection == 1, "delete on an empty filter keeps the selection")
picker.typeInPicker("\u{F700}")
assert(picker.filter.isEmpty && picker.selection == 1, "arrow characters are ignored")
picker.typeInPicker("node.js")
assert(picker.filter == "node.js", "the filter keeps punctuation")
for _ in 0..<7 { picker.deleteInPicker() }
picker.typeInPicker("GENERAL")
assert(picker.matches.map(\.id) == ["general"])
picker.closePicker()
assert(!picker.picking && picker.collection.id == "stoic", "esc keeps the collection")

// User collections: a JSON file with a name and quotes, used whatever the language.
let valid = Data(#"{"name": " Programación ", "quotes": [{"text": " Talk is cheap. ", "source": "Linus Torvalds"}, {"text": "Sin fuente."}]}"#.utf8)
let parsed = try! Collection.parse(valid, id: "file:p.json")
assert(parsed.collection.name == "Programación" && parsed.skipped == 0, "parsed \(parsed)")
assert(parsed.collection.es == [Quote(text: "Talk is cheap.", source: "Linus Torvalds"), Quote(text: "Sin fuente.")], "quotes \(parsed.collection.es)")
assert(parsed.collection.es == parsed.collection.en)
let tooLong = String(repeating: "x", count: Collection.maxChars + 1)
let trimmed = try! Collection.parse(Data(#"{"name": "A", "quotes": [{"text": "ok"}, {"text": "  "}, {"text": "\#(tooLong)"}]}"#.utf8), id: "a")
assert(Collection.maxChars == 300 && trimmed.collection.es.map(\.text) == ["ok"] && trimmed.skipped == 2, "skipped \(trimmed.skipped)")
// Whitespace runs become one space; emoji and wide characters are skipped.
let wide = try! Collection.parse(Data(#"{"name": "W", "quotes": [{"text": "a\n\tb\u00a0 c"}, {"text": "hola 😀"}, {"text": "日本"}, {"text": "한국"}, {"text": "カナ"}, {"text": "ＡＢ"}, {"text": "te \u2764\ufe0f"}, {"text": "ojo \u26a0\ufe0f"}]}"#.utf8), id: "w")
assert(wide.collection.es.map(\.text) == ["a b c"] && wide.skipped == 7, "wide \(wide.collection.es) \(wide.skipped)")

// load: broken files become problems, the valid one still loads.
let folder = tempDir()
try! valid.write(to: folder.appendingPathComponent("prog.json"))
try! Data("not json".utf8).write(to: folder.appendingPathComponent("bad.json"))
try! Data(#"{"name": "Sin frases"}"#.utf8).write(to: folder.appendingPathComponent("empty.json"))
try! Data("ignored".utf8).write(to: folder.appendingPathComponent("notes.txt"))
let loaded = Collection.load(from: folder)
assert(loaded.collections.map(\.id) == ["file:prog.json"], "loaded \(loaded.collections.map(\.id))")
assert(loaded.problems.count == 2 && loaded.problems.allSatisfy { $0.hasPrefix("bad.json") || $0.hasPrefix("empty.json") }, "problems \(loaded.problems)")
// Files over 1 MB and things that are not regular files are reported, not read.
let odd = tempDir()
try! Data(count: 1_000_001).write(to: odd.appendingPathComponent("big.json"))
try! FileManager.default.createDirectory(at: odd.appendingPathComponent("dir.json"), withIntermediateDirectories: true)
let oddLoaded = Collection.load(from: odd)
assert(oddLoaded.collections.isEmpty && oddLoaded.problems == ["big.json: más de 1 MB", "dir.json: no es un archivo normal"], "odd \(oddLoaded.problems)")

// A Session lists file collections after the built-ins and practices with them.
let builtInIds = Collection.builtIn.map(\.id)
let userDefaults = freshDefaults()
let user = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: folder, defaults: userDefaults)
assert(user.collections.map(\.id) == builtInIds + ["file:prog.json"] && user.problems.count == 2, "collections \(user.collections.map(\.id))")
user.choose(user.collections.last!)
assert(user.round.quotes.allSatisfy { parsed.collection.es.contains($0) } && !user.round.quotes.isEmpty, "file quotes \(user.round.quotes)")

// Favorites come first; ⌃f keeps the same collection selected as it moves.
user.openPicker()
assert(user.selection == builtInIds.count)
user.toggleFavoritePicked()
assert(user.matches.map(\.id) == ["file:prog.json"] + builtInIds && user.selection == 0, "favorite first \(user.matches.map(\.id))")
user.toggleFavoritePicked()
assert(user.matches.map(\.id) == builtInIds + ["file:prog.json"] && user.selection == builtInIds.count, "unfavorited")
user.closePicker()

// A chosen file collection whose file is deleted falls back to General.
try! FileManager.default.removeItem(at: folder.appendingPathComponent("prog.json"))
user.reloadCollections()
assert(user.collection.id == "general" && user.collections.count == builtInIds.count, "fallback \(user.collection.id)")
// The fallback lives in memory only: the saved collection comes back with its file, also after a relaunch.
try! valid.write(to: folder.appendingPathComponent("prog.json"))
user.reloadCollections()
assert(user.collection.id == "file:prog.json", "back \(user.collection.id)")
let relaunched = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: folder, defaults: userDefaults)
assert(relaunched.collection.id == "file:prog.json", "relaunch \(relaunched.collection.id)")

// Clicking a picker row chooses that collection and closes the picker, like moving to it and pressing return.
let clickDir = tempDir()
let clicked = Session(history: History(url: clickDir.appendingPathComponent("history.json")), folder: clickDir, defaults: freshDefaults())
clicked.openPicker()
let second = clicked.matches[1]
clicked.chooseMatch(at: 1)
assert(clicked.collection == second && !clicked.picking, "clicked \(clicked.collection.id)")

// First-launch welcome: empty history and no `welcomed` flag. The first keystroke or closing the panel ends it for good.
let welcomeDefaults = freshDefaults()
let welcomeURL = tempDir().appendingPathComponent("history.json")
let welcomeSession = Session(history: History(url: welcomeURL), folder: tempDir(), defaults: welcomeDefaults)
assert(welcomeSession.welcome, "a fresh install shows the welcome")
welcomeSession.type("a", now: t0)
assert(!welcomeSession.welcome && welcomeDefaults.bool(forKey: "welcomed"), "the first keystroke ends the welcome")
assert(!Session(history: History(url: welcomeURL), folder: tempDir(), defaults: welcomeDefaults).welcome, "a second launch does not welcome")

// Closing the panel and quitting end it too: closing through `windowDidChangeOcclusionState`, quitting directly.
let closedDefaults = freshDefaults()
let closed = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: closedDefaults)
assert(closed.welcome, "welcome before closing")
closed.endWelcome()
assert(!closed.welcome && closedDefaults.bool(forKey: "welcomed"), "closing the panel ends the welcome")

// A user who already has rounds (an update, or a history migrated from AitorTyper) gets no welcome.
let withRoundsURL = tempDir().appendingPathComponent("history.json")
var withRoundsHistory = History(url: withRoundsURL)
try! withRoundsHistory.add(RoundResult(date: Date(), lang: .es, wpm: 40, accuracy: 1, seconds: 30))
let withRoundsDefaults = freshDefaults()
let withRounds = Session(history: withRoundsHistory, folder: tempDir(), defaults: withRoundsDefaults)
assert(!withRounds.welcome, "a history with a round gets no welcome")
// Ending a welcome that is not showing writes nothing.
withRounds.endWelcome()
assert(withRoundsDefaults.object(forKey: "welcomed") == nil, "ending no welcome changes nothing")

// A history file that cannot be read has rounds on disk: no welcome, and the flag stays unsaved.
let brokenWelcomeURL = tempDir().appendingPathComponent("history.json")
try! Data("not json".utf8).write(to: brokenWelcomeURL)
let brokenDefaults = freshDefaults()
let brokenWelcome = Session(history: History(url: brokenWelcomeURL), folder: tempDir(), defaults: brokenDefaults)
assert(!brokenWelcome.welcome, "an unreadable history gets no welcome")
brokenWelcome.endWelcome()
assert(brokenDefaults.object(forKey: "welcomed") == nil, "no welcome to save")

// A deletion is not a keystroke: `type("")` leaves the welcome showing.
let untouchedDefaults = freshDefaults()
let untouched = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: untouchedDefaults)
untouched.type("", now: t0)
assert(untouched.welcome && untouchedDefaults.object(forKey: "welcomed") == nil, "type(\"\") does not end the welcome")

// A zero-byte history.json is an existing file the app cannot read, not a missing one: no welcome.
let emptyHistoryURL = tempDir().appendingPathComponent("history.json")
try! Data().write(to: emptyHistoryURL)
assert(!Session(history: History(url: emptyHistoryURL), folder: tempDir(), defaults: freshDefaults()).welcome, "an empty history file gets no welcome")

// The welcome names the shortcut the app really holds, and which one to change while another app owns it.
let shortcutDefaults = freshDefaults()
let shortcutSession = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: shortcutDefaults)
shortcutSession.setShortcut("⌥⇧T", active: true)
assert(shortcutSession.welcomeText == "Aiber Typer vive en la barra de menús. Pulsa ⌥⇧T desde cualquier app para abrir este panel.", "welcome \(shortcutSession.welcomeText)")
shortcutSession.setShortcut("⌃⌥K", active: true)
assert(shortcutSession.welcomeText == "Aiber Typer vive en la barra de menús. Pulsa ⌃⌥K desde cualquier app para abrir este panel.", "welcome \(shortcutSession.welcomeText)")
shortcutSession.setShortcut("⌃⌥K", active: false)
assert(shortcutSession.welcomeText == "Aiber Typer vive en la barra de menús. ⌃⌥K está ocupado por otra app: elige otro atajo en Ajustes.", "busy \(shortcutSession.welcomeText)")

// The documented examples parse, with every quote kept and sourced.
for (file, quotes) in [("Programming.json", 8), ("AIProgramming.es.json", 64)] {
    let example = try! Collection.parse(Data(contentsOf: URL(fileURLWithPath: "../../examples/\(file)")), id: "file:\(file)")
    assert(example.skipped == 0 && example.collection.es.count >= quotes && example.collection.es.allSatisfy { $0.source != nil }, "example \(file)")
}

// HotKey: only combinations with ⌘, ⌥ or ⌃ are accepted, and the label lists the modifiers in macOS order.
func keyEvent(_ chars: String, code: UInt16, _ flags: NSEvent.ModifierFlags) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                     characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!
}
assert(HotKey(event: keyEvent("t", code: 17, [])) == nil && HotKey(event: keyEvent("T", code: 17, .shift)) == nil, "needs ⌘, ⌥ or ⌃")
let recorded = HotKey(event: keyEvent("t", code: 17, [.option, .shift]))
assert(recorded == .standard && recorded?.label == "⌥⇧T", "recorded \(String(describing: recorded))")
assert(HotKey(event: keyEvent(" ", code: 49, [.command, .control]))?.label == "⌃⌘Espacio")
// ⌘+letter belongs to apps and ⌥+letter types accents.
assert(HotKey(event: keyEvent("c", code: 8, .command)) == nil && HotKey(event: keyEvent("C", code: 8, [.command, .shift])) == nil, "⌘C")
assert(HotKey(event: keyEvent("e", code: 14, .option)) == nil, "⌥E")
// ⌥ plus a symbol key types that symbol (⌥+ is ] on a Spanish keyboard), and a dead key types one once composed.
assert(HotKey(event: keyEvent("+", code: 30, .option)) == nil, "⌥+")
let deadKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .option, timestamp: 0, windowNumber: 0, context: nil,
                               characters: "æ", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 39)!
assert(HotKey(event: deadKey) == nil, "⌥ dead key")
// Keys that type nothing still work with ⌥ alone, recorded and saved.
let optionArrow = HotKey(event: keyEvent("\u{F702}", code: 123, .option))
assert(optionArrow?.label == "⌥←", "⌥← \(String(describing: optionArrow))")
UserDefaults.standard.set(try! JSONEncoder().encode(optionArrow), forKey: "hotKey")
assert(HotKey.saved == optionArrow, "saved ⌥← kept")
UserDefaults.standard.set(try! JSONEncoder().encode(HotKey(code: 30, mods: UInt32(optionKey), key: "+")), forKey: "hotKey")
assert(HotKey.saved == .standard, "saved ⌥+ refused")
// A saved shortcut without ⌘, ⌥ or ⌃ falls back to the default.
UserDefaults.standard.set(try! JSONEncoder().encode(HotKey(code: 17, mods: UInt32(shiftKey), key: "T")), forKey: "hotKey")
assert(HotKey.saved == .standard, "saved fallback")
UserDefaults.standard.set(try! JSONEncoder().encode(HotKey(code: 8, mods: UInt32(cmdKey), key: "C")), forKey: "hotKey")
assert(HotKey.saved == .standard, "saved ⌘C refused")
UserDefaults.standard.set(try! JSONEncoder().encode(HotKey(code: 14, mods: UInt32(optionKey), key: "E")), forKey: "hotKey")
assert(HotKey.saved == .standard, "saved ⌥E refused")
UserDefaults.standard.removeObject(forKey: "hotKey")

// A file that turns corrupt while running is kept, not overwritten with the rounds in memory.
let laterURL = tempDir().appendingPathComponent("history.json")
var later = History(url: laterURL)
try! later.add(RoundResult(date: Date(), lang: .es, wpm: 30, accuracy: 1, seconds: 30))
try! Data("[ broken".utf8).write(to: laterURL)
var laterThrew = false
do { try later.add(RoundResult(date: Date(), lang: .es, wpm: 40, accuracy: 1, seconds: 30)) } catch { laterThrew = true }
assert(laterThrew && (try! String(contentsOf: laterURL, encoding: .utf8)) == "[ broken", "later corrupt history kept")

// A valid file over 1 MB is refused at parse, so import never copies what load would skip.
let hugeQuotes = Array(repeating: #"{"text": "\#(String(repeating: "a", count: 250))"}"#, count: 4500).joined(separator: ",")
let huge = Data(#"{"name": "Huge", "quotes": [\#(hugeQuotes)]}"#.utf8)
assert(huge.count > 1_000_000 && (try? Collection.parse(huge, id: "file:huge.json")) == nil, "parse refuses over 1 MB")

// Default support paths live under ~/Library/Application Support/AiberTyper, and migrate/merge from AitorTyper.
assert(Collection.folder.path.hasSuffix("/AiberTyper/Colecciones"), "folder \(Collection.folder.path)")
assert(History.defaultURL.path.hasSuffix("/AiberTyper/history.json"), "history \(History.defaultURL.path)")
let support = tempDir()
let legacyHistoryURL = support.appendingPathComponent("AitorTyper/history.json")
let aiberHistoryURL = support.appendingPathComponent("AiberTyper/history.json")
var legacyHistory = History(url: legacyHistoryURL)
try! legacyHistory.add(RoundResult(date: t0, lang: .es, wpm: 55, accuracy: 1, seconds: 30))
try! legacyHistory.add(RoundResult(date: t0.addingTimeInterval(10), lang: .es, wpm: 62, accuracy: 1, seconds: 30))
var aiberHistory = History(url: aiberHistoryURL)
try! aiberHistory.add(RoundResult(date: t0.addingTimeInterval(20), lang: .es, wpm: 70, accuracy: 1, seconds: 30))
let mergedHistory = History(url: aiberHistoryURL)
assert(mergedHistory.rounds.map(\.wpm) == [55, 62, 70], "merged \(mergedHistory.rounds.map(\.wpm))")
assert(History(url: legacyHistoryURL).rounds.count == 2, "legacy history kept intact")
let legacyCols = support.appendingPathComponent("AitorTyper/Colecciones")
try! FileManager.default.createDirectory(at: legacyCols, withIntermediateDirectories: true)
try! valid.write(to: legacyCols.appendingPathComponent("prog.json"))
let aiberCols = support.appendingPathComponent("AiberTyper/Colecciones")
assert(Collection.load(from: aiberCols).collections.map(\.id) == ["file:prog.json"], "migrated collection")
// The copy runs once: a collection deleted by hand stays deleted.
try! FileManager.default.removeItem(at: aiberCols.appendingPathComponent("prog.json"))
assert(Collection.load(from: aiberCols).collections.isEmpty, "deleted collection came back")

// Settings saved under the old bundle id are copied once, without overwriting newer ones.
let oldSuite = "aibertyper.selfcheck.old.\(UUID().uuidString)", newSuite = "aibertyper.selfcheck.new.\(UUID().uuidString)"
let oldDefaults = UserDefaults(suiteName: oldSuite)!, newDefaults = UserDefaults(suiteName: newSuite)!
oldDefaults.set("en", forKey: "lang")
oldDefaults.set("stoic", forKey: "pack")
oldDefaults.set(["cinema"], forKey: "favorites")
oldDefaults.set(Data("k".utf8), forKey: "hotKey")
oldDefaults.set(true, forKey: "hideImportHelp")
newDefaults.set(["books"], forKey: "favorites")
migrateDefaults(from: oldDefaults, to: newDefaults)
assert(newDefaults.string(forKey: "lang") == "en" && newDefaults.string(forKey: "pack") == "stoic"
    && newDefaults.data(forKey: "hotKey") == Data("k".utf8) && newDefaults.bool(forKey: "hideImportHelp"), "defaults copied")
assert(newDefaults.stringArray(forKey: "favorites") == ["books"], "newer favorites kept")
for suite in [oldSuite, newSuite] { UserDefaults.standard.removePersistentDomain(forName: suite) }

// install: a valid file is copied into the folder (created if missing) and loads under the returned id.
let inbox = tempDir()
let shelf = tempDir().appendingPathComponent("Colecciones")
try! valid.write(to: inbox.appendingPathComponent("prog.json"))
let installedId = try! Collection.install(inbox.appendingPathComponent("prog.json"), into: shelf)
assert(installedId == "file:prog.json" && Collection.load(from: shelf).collections.map(\.id) == [installedId], "installed \(installedId)")
// A broken file is refused with the same wording load uses, and never lands in the folder.
try! Data("not json".utf8).write(to: inbox.appendingPathComponent("bad.json"))
var installError = ""
do { _ = try Collection.install(inbox.appendingPathComponent("bad.json"), into: shelf) } catch { installError = error.localizedDescription }
assert(installError == "JSON no válido" && !FileManager.default.fileExists(atPath: shelf.appendingPathComponent("bad.json").path), "refused \(installError)")
assert(loaded.problems.contains("bad.json: JSON no válido"), "load wording \(loaded.problems)")
// Re-importing a file from the folder itself keeps it instead of trashing its own source.
let again = try! Collection.install(shelf.appendingPathComponent("prog.json"), into: shelf)
assert(again == installedId && (try! Data(contentsOf: shelf.appendingPathComponent("prog.json"))) == valid, "same file kept")
// Replacing a different file moves the old one to the user's real Trash, so it is not exercised here.

// Panel keys: the typing view and the picker each map keys their own way.
func panelKey(_ chars: String, _ code: Int, _ flags: NSEvent.ModifierFlags = [], picking: Bool = false) -> PanelKey {
    PanelKey(event: keyEvent(chars, code: UInt16(code), flags), picking: picking)
}
assert(panelKey("\u{1b}", kVK_Escape) == .hide && panelKey("\t", kVK_Tab) == .toggleLanguage && panelKey("\t", kVK_Tab, .shift) == .openPicker)
assert(panelKey("\r", kVK_Return) == .newRound && panelKey("\u{3}", kVK_ANSI_KeypadEnter) == .newRound)
// Keys that would move the hidden field's caret are swallowed; everything else types.
for code in [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete] {
    assert(panelKey("\u{F702}", code) == .ignore, "swallowed \(code)")
}
assert(panelKey("j", kVK_ANSI_J) == .pass && panelKey("a", kVK_ANSI_A) == .pass && panelKey("\u{7f}", kVK_Delete) == .pass, "typing keys pass")
// In the picker plain j/k filter; ⌃j/⌃k and the arrows move.
assert(panelKey("j", kVK_ANSI_J, picking: true) == .filter("j") && panelKey("K", kVK_ANSI_K, .shift, picking: true) == .filter("K"), "plain j/k filter")
assert(panelKey("j", kVK_ANSI_J, .control, picking: true) == .move(1) && panelKey("k", kVK_ANSI_K, .control, picking: true) == .move(-1), "⌃j/⌃k move")
assert(panelKey("\u{F701}", kVK_DownArrow, picking: true) == .move(1) && panelKey("\u{F700}", kVK_UpArrow, picking: true) == .move(-1), "arrows move")
assert(panelKey("f", kVK_ANSI_F, .control, picking: true) == .favorite && panelKey("i", kVK_ANSI_I, .control, picking: true) == .importCollections)
assert(panelKey("\u{1b}", kVK_Escape, picking: true) == .closePicker && panelKey("\t", kVK_Tab, picking: true) == .closePicker
    && panelKey("\t", kVK_Tab, .shift, picking: true) == .closePicker, "esc and tab close the picker")
assert(panelKey("\r", kVK_Return, picking: true) == .choose && panelKey("\u{7f}", kVK_Delete, picking: true) == .delete)
assert(panelKey("a", kVK_ANSI_A, .command, picking: true) == .ignore && panelKey("x", kVK_ANSI_X, .control, picking: true) == .ignore, "⌘ and other ⌃ keys do nothing")
// ⌘, opens the settings window from the typing view and the picker; a plain comma still types and filters.
assert(panelKey(",", kVK_ANSI_Comma, .command) == .settings && panelKey(",", kVK_ANSI_Comma, .command, picking: true) == .settings, "⌘,")
assert(panelKey(",", kVK_ANSI_Comma) == .pass && panelKey(",", kVK_ANSI_Comma, picking: true) == .filter(","), "plain comma")

// Round keeps the keystrokes typed while everything before them was right, with the target characters around them.
var watched = Round(quotes: [Quote(text: "hola")])
for text in ["h", "hx", "hxl", "hx", "h", "ho"] { watched.type(text, now: t0) }
assert(watched.strokes == [
    Round.Stroke(expected: "h", typed: "h", previous: nil, next: "o"),
    Round.Stroke(expected: "o", typed: "x", previous: "h", next: "l"), // the "l" typed after this error is not kept
    Round.Stroke(expected: "o", typed: "o", previous: "h", next: "l"),
], "strokes \(watched.strokes)")
// Each stroke keeps the seconds since the previous keystroke; a gap over `Round.pause` is a pause and gets none.
var timed = Round(quotes: [Quote(text: "hola mundo")])
for (text, at) in [("h", 0.0), ("ho", 0.15), ("hol", 0.31), ("hola", 2.9), ("hola ", 3.05)] { timed.type(text, now: t0.addingTimeInterval(at)) }
assert(timed.strokes.map { $0.time.map { ($0 * 100).rounded() } } == [nil, 15, 16, nil, 15], "times \(timed.strokes.map(\.time))")
// A deletion is a keystroke too; characters that arrive together share one keystroke, so only the first is timed.
var fixed = Round(quotes: [Quote(text: "abcd")])
for (text, at) in [("a", 0.0), ("ax", 0.2), ("a", 0.5), ("abc", 0.6)] { fixed.type(text, now: t0.addingTimeInterval(at)) }
assert(fixed.strokes.map { $0.time.map { ($0 * 10).rounded() } } == [nil, 2, 1, nil], "times after a fix \(fixed.strokes.map(\.time))")
// A clock set back between two keystrokes gives no time: a negative one would make stats.json unreadable.
var setBack = Round(quotes: [Quote(text: "abc")])
for (text, at) in [("a", 0.0), ("ab", -0.5)] { setBack.type(text, now: t0.addingTimeInterval(at)) }
assert(setBack.strokes.map(\.time) == [nil, nil], "clock set back \(setBack.strokes.map(\.time))")
assert(accent.strokes == [Round.Stroke(expected: "á", typed: "á", previous: nil, next: nil)], "a composed dead key is one right keystroke")
// An accent composed after a wrong letter changes no stroke: its position recorded none.
var lateAccent = Round(quotes: [Quote(text: "aá")])
for text in ["x", "x´", "xá"] { lateAccent.type(text, now: t0) }
assert(lateAccent.strokes == [Round.Stroke(expected: "a", typed: "x", previous: nil, next: "á")], "late accent \(lateAccent.strokes)")

// Round speed curve: one speed per 2 s window from the first keystroke to the last change; consistency is
// 1 − standard deviation / mean. A whole-second base date keeps the window edges exact.
let z = Date(timeIntervalSinceReferenceDate: 0)
/// Types `text` one character per entry of `times` (seconds from `z`).
func typed(_ text: String, at times: [Double]) -> Round {
    var round = Round(quotes: [Quote(text: text)])
    for (i, at) in times.enumerated() { round.type(String(text.prefix(i + 1)), now: z.addingTimeInterval(at)) }
    return round
}
let steady = typed(String(repeating: "a", count: 25), at: (0..<25).map { Double($0) * 0.5 })
assert(steady.speeds().count == 6 && steady.speeds().allSatisfy { abs($0 - 24) < 1e-9 }, "steady \(steady.speeds())") // 4 chars / 5 / (2 s / 60)
assert(abs(steady.consistency! - 1) < 1e-9, "steady consistency \(String(describing: steady.consistency))")
let dip = typed(String(repeating: "a", count: 11), at: [0, 0.5, 1, 1.5, 2, 3, 4, 4.5, 5, 5.5, 6])
assert(zip(dip.speeds(), [24.0, 12, 24]).allSatisfy { abs($0 - $1) < 1e-9 } && dip.speeds().count == 3, "dip \(dip.speeds())")
assert(abs(dip.consistency! - (1 - 32.0.squareRoot() / 20)) < 1e-9, "dip consistency \(String(describing: dip.consistency))") // mean 20, variance 32
let short = typed("abcd", at: [0, 1, 2, 2.5])
assert(short.speeds().count == 1 && abs(short.speeds()[0] - 14.4) < 1e-9 && short.consistency == nil, "short \(short.speeds())")
var deleted = Round(quotes: [Quote(text: "abcdefghij")])
for (text, at) in [("a", 0.0), ("ab", 0.5), ("abc", 1), ("abcd", 1.5), ("abcde", 2), ("abc", 3), ("abcd", 4)] {
    deleted.type(text, now: z.addingTimeInterval(at))
}
assert(deleted.speeds().count == 2 && abs(deleted.speeds()[0] - 24) < 1e-9 && deleted.speeds()[1] == 0, "deletion \(deleted.speeds())") // 5 → 4 correct clamps at 0
assert(deleted.consistency == 0, "deletion consistency \(String(describing: deleted.consistency))") // mean 12, deviation 12
assert(Round(quotes: [Quote(text: "ab")]).speeds().isEmpty, "no keystroke, no curve")

/// `count` keystrokes on `key`, each typed as `typed`.
func strokes(_ key: Character, typed: Character, after previous: Character? = nil, count: Int) -> [Round.Stroke] {
    Array(repeating: Round.Stroke(expected: key, typed: typed, previous: previous, next: nil), count: count)
}

// A key is weak only once enough keystrokes show it fails more than the rest; its tip names the cause.
var stats = KeyStats()
stats.learn(strokes("a", typed: "a", count: 200) + strokes("p", typed: "o", count: 5) + strokes("p", typed: "p", count: 5))
assert(stats.weakKeys.isEmpty && stats.tips.isEmpty && stats.missRate("p") == nil, "10 keystrokes on p are not enough")
stats.learn(strokes("p", typed: "o", count: 10) + strokes("p", typed: "p", count: 10))
assert(stats.weakKeys == ["p"] && stats.weakPairs.isEmpty, "weak \(stats.weakKeys) \(stats.weakPairs)")
assert(abs(stats.missRate("p")! - 0.5) < 0.001 && stats.missRate("a") == 0, "miss rate")
assert(stats.tips == ["Fallas «P» el 50% de las veces: escribes «O», la tecla de al lado. La mano derecha se te va hacia la izquierda; recoloca los índices en F y J."], "tips \(stats.tips)")

// Rounds fade only the keys and pairs they contain: a weak key that stops coming up keeps its tip, and one
// practised without misses forgets the old ones faster than plain counts would.
var faded = stats
for _ in 0..<30 { faded.learn(strokes("a", typed: "a", count: 10)) }
assert(faded.weakKeys == ["p"] && abs((faded.missRate("p") ?? 0) - 0.5) < 0.001, "kept \(faded.weakKeys) \(String(describing: faded.missRate("p")))")
for _ in 0..<20 { faded.learn(strokes("p", typed: "p", count: 5)) }
assert((faded.missRate("p") ?? 1) < 0.105, "faded \(String(describing: faded.missRate("p")))") // 14.9/129.8 = 0.115 without fading

// Errors spread evenly point at no key.
var even = KeyStats()
even.learn("ab".flatMap { strokes($0, typed: $0, count: 90) + strokes($0, typed: "x", count: 10) })
assert(even.weakKeys.isEmpty && even.tips.isEmpty, "even \(even.weakKeys)")

// A pair is weak when the key fails more after that one key than it does anywhere else.
var paired = KeyStats()
paired.learn(strokes("a", typed: "a", count: 300) + strokes("q", typed: "q", after: "u", count: 100)
    + strokes("q", typed: "w", after: "e", count: 12) + strokes("q", typed: "q", after: "e", count: 12))
assert(paired.weakPairs == ["eq"], "pairs \(paired.weakPairs)")
assert(paired.tips.last == "Fallas «Q» sobre todo después de «E» (el 50% de las veces). Las dos van con la mano izquierda: al pulsar «E» la mano se mueve y pierde su sitio. Vuelve a la fila central antes de «Q».", "pair tip \(paired.tips)")

// The other causes: a skipped letter, Shift, an accent, the same finger on another row, the other hand.
func tip(_ key: Character, typed: Character, next: Character? = nil) -> String {
    var s = KeyStats()
    s.learn(strokes("a", typed: "a", count: 200) + Array(repeating: Round.Stroke(expected: key, typed: typed, previous: nil, next: next), count: 20))
    return s.tips.first ?? ""
}
assert(tip("o", typed: "l", next: "l").hasSuffix("te la saltas y escribes la letra siguiente. Tus dedos van por delante; baja el ritmo en esa letra."), tip("o", typed: "l", next: "l"))
assert(tip("P", typed: "p").hasSuffix("por la mayúscula. Mantén Shift con el meñique de la otra mano hasta soltar la letra."), tip("P", typed: "p"))
assert(tip("á", typed: "a").hasSuffix("por el acento. Pulsa primero el acento y después la vocal, sin correr entre las dos."), tip("á", typed: "a"))
assert(tip("o", typed: "l").hasSuffix("escribes «L», el mismo dedo en otra fila. Mueve solo el anular derecho hasta la fila superior, sin desplazar la mano."), tip("o", typed: "l"))
assert(tip("p", typed: "q").hasSuffix("escribes «Q», la misma posición en la otra mano. «P» va con el meñique derecho."), tip("p", typed: "q"))
// Shift and accents fail both ways: one missing, or one too many.
assert(tip("p", typed: "P").hasSuffix("por una mayúscula de más. Suelta Shift antes de pulsar la letra."), tip("p", typed: "P"))
assert(tip("e", typed: "é").hasSuffix("por un acento de más. Mira si la palabra lo lleva antes de pulsar el acento."), tip("e", typed: "é"))
assert(tip("b", typed: "v").hasSuffix("escribes «V», la tecla de al lado. Las dos van con el índice izquierdo: estira solo el dedo hasta «B» y devuélvelo a su sitio."), tip("b", typed: "v"))
assert(tip(",", typed: ".") == "Fallas «,» el 100% de las veces: sueles escribir «.». Practícala despacio hasta que salga sola.", tip(",", typed: "."))

// Adaptive practice: a quote weighs more the larger the share of its characters that are weak keys or close a
// weak pair, and pickQuotes puts heavier quotes first more often.
assert(stats.weight()(Quote(text: "aaaa")) == 1 && stats.weight()(Quote(text: "Papa")) == 16, "2 of 4 characters are weak")
var onlyPair = KeyStats()
onlyPair.learn(strokes("q", typed: "q", after: "u", count: 100) + strokes("q", typed: "w", after: "e", count: 12) + strokes("q", typed: "q", after: "e", count: 12))
assert(onlyPair.weakKeys.isEmpty && onlyPair.weight()(Quote(text: "que eq")) == 6, "1 of 6 characters closes a weak pair")
assert(pickQuotes(from: four, chars: 3, maxChars: .max, weight: { $0.text == "bbbb" ? 1e12 : 1 }).map(\.text) == ["bbbb"], "weighted pick")

// A weak key graduates when a round takes it off the list by lowering its own miss rate.
var weakP = KeyStats()
weakP.learn(strokes("a", typed: "a", count: 180) + strokes("a", typed: "s", count: 20) + strokes("p", typed: "o", count: 10) + strokes("p", typed: "p", count: 10))
assert(weakP.weakKeys == ["p"] && weakP.progress(since: weakP) == nil, "weak before \(weakP.weakKeys)")
var improved = weakP
improved.learn(strokes("p", typed: "p", count: 60))
assert(improved.weakKeys.isEmpty && improved.progress(since: weakP) == "«P» ya no es una tecla débil.", "graduated \(improved.weakKeys)")
// Still weak although it went down: no message.
var notYet = weakP
notYet.learn(strokes("p", typed: "p", count: 5))
assert(notYet.weakKeys == ["p"] && notYet.progress(since: weakP) == nil, "not yet \(notYet.weakKeys)")
// Off the list only because the overall miss rate went up: no message.
var worse = weakP
worse.learn(strokes("a", typed: "s", count: 200))
assert(!worse.weakKeys.contains("p") && worse.progress(since: weakP) == nil, "worse \(worse.weakKeys)")
// A pair graduates the same way, and a key comes first when both do.
var pairDone = paired
pairDone.learn(strokes("q", typed: "q", after: "e", count: 200))
assert(!pairDone.weakPairs.contains("eq") && pairDone.progress(since: paired) == "«Q» después de «E» ya no es un par débil.", "pair \(pairDone.weakPairs)")
var both = weakP
both.learn(strokes("q", typed: "q", after: "u", count: 100) + strokes("q", typed: "w", after: "e", count: 12) + strokes("q", typed: "q", after: "e", count: 12))
var bothDone = both
bothDone.learn(strokes("q", typed: "q", after: "e", count: 200) + strokes("p", typed: "p", count: 200))
assert(both.weakKeys.contains("p") && both.weakPairs.contains("eq") && !bothDone.weakKeys.contains("p") && !bothDone.weakPairs.contains("eq") && bothDone.progress(since: both) == "«P» ya no es una tecla débil.",
    "both \(both.weakKeys) \(both.weakPairs) -> \(bothDone.weakKeys) \(bothDone.weakPairs)")

// Fingers and hands sum the keys they type (accents with their letter), with the keycaps' threshold.
assert(KeyStats.fingerNames == ["meñique izquierdo", "anular izquierdo", "corazón izquierdo", "índice izquierdo",
    "índice derecho", "corazón derecho", "anular derecho", "meñique derecho"], "\(KeyStats.fingerNames)")
var hands = KeyStats()
hands.learn(strokes("f", typed: "f", count: 15) + strokes("g", typed: "h", count: 5) + strokes("á", typed: "a", count: 10)
    + strokes("j", typed: "j", count: 19) + strokes("p", typed: "p", count: 30) + strokes(" ", typed: "x", count: 30))
assert(hands.missRate(finger: 3) == 0.25 && hands.missRate(finger: 0) == nil && hands.missRate(finger: 4) == nil
    && hands.missRate(finger: 7) == 0 && hands.missRate(finger: 1) == nil, "fingers \((0..<8).map { hands.missRate(finger: $0) })")
assert(hands.missRate(left: true) == 0.5 && hands.missRate(left: false) == 0, "hands")
assert(KeyStats().missRate(left: true) == nil, "no data")

/// Hits on `key`, one per time in `times` (seconds since the keystroke before).
func timedHits(_ key: Character, after previous: Character? = nil, _ times: [Double]) -> [Round.Stroke] {
    times.map { Round.Stroke(expected: key, typed: key, previous: previous, next: nil, time: $0) }
}
func times(_ time: Double, _ count: Int) -> [Double] { Array(repeating: time, count: count) }

// A key is slow once enough timed keystrokes show it takes longer than the user's keys do overall.
var slowB = KeyStats()
slowB.learn(timedHits("a", times(0.1, 180)) + timedHits("b", times(0.2, 19)) + Array(repeating: Round.Stroke(expected: "b", typed: "b", previous: nil, next: nil), count: 1))
assert(slowB.slowKeys.isEmpty && slowB.slowness("b") == nil && slowB.tips.isEmpty, "19 timed keystrokes are not enough \(slowB.slowKeys)")
slowB = KeyStats()
slowB.learn(timedHits("a", times(0.1, 180)) + timedHits("b", times(0.2, 20)))
assert(slowB.slowKeys == ["b"] && slowB.slowPairs.isEmpty && slowB.weakKeys.isEmpty, "slowB \(slowB.slowKeys)")
assert(abs(slowB.slowness("b")! - (0.2 / 0.11 - 1)) < 1e-9 && slowB.slowness("a")! < 0, "slowness \(String(describing: slowB.slowness("b")))")
assert(slowB.tips == ["Dudas en «B»: tardas un 82% más que en el resto. Es un estiramiento del índice izquierdo: alarga el dedo sin mover la mano y vuelve a la F."], "slowB tip \(slowB.tips)")
// A key above the bar on average but too uneven to be sure is not slow.
var uneven = KeyStats()
uneven.learn(timedHits("a", times(0.25, 200)) + timedHits("b", (0..<20).map { $0 % 2 == 0 ? 0.05 : 0.55 }))
assert(uneven.slowKeys.isEmpty && uneven.slowness("b")! > 0, "uneven \(uneven.slowKeys)")
// Slow keys and pairs weigh a quote like weak ones.
assert(slowB.weight()(Quote(text: "abab")) == 16, "2 of 4 characters are slow")

// The other slow keys and the slow pairs: the cause comes from where the fingers are.
func slowTip(_ key: Character, after previous: Character? = nil) -> String {
    var s = KeyStats()
    s.learn(timedHits(previous == nil ? "a" : key, times(0.1, 100)) + timedHits(key, after: previous, times(0.2, 20)))
    return s.tips.last ?? ""
}
assert(slowTip("p") == "Dudas en «P»: tardas un 71% más que en el resto. Está en la fila superior: mueve solo el meñique derecho y vuelve a la fila central.", slowTip("p"))
assert(slowTip("s").hasSuffix("en el resto. Va con el anular izquierdo; practícala despacio hasta que salga sola."), slowTip("s"))
assert(slowTip("h").hasSuffix("en el resto. Es un estiramiento del índice derecho: alarga el dedo sin mover la mano y vuelve a la J."), slowTip("h"))
assert(slowTip(",") == "Dudas en «,»: tardas un 71% más que en el resto.", slowTip(","))
assert(slowTip("e", after: "d") == "Dudas en «E» después de «D»: tardas un 71% más que en otras «E». Las dos van con el corazón izquierdo: mueve el dedo directo de una a otra, sin volver a la fila central.", slowTip("e", after: "d"))
assert(slowTip("e", after: "e").hasSuffix("otras «E». Es una letra doble: pulsa dos veces seguidas sin levantar la mano."), slowTip("e", after: "e"))
assert(slowTip("e", after: "s").hasSuffix("otras «E». Cambias de fila con la mano izquierda: deja la muñeca quieta y mueve solo los dedos."), slowTip("e", after: "s"))
assert(slowTip("e", after: "w").hasSuffix("otras «E». Las dos van con la mano izquierda: encadénalas como un solo gesto."), slowTip("e", after: "w"))
assert(slowTip("e", after: "j").hasSuffix("otras «E». Van con manos distintas: prepara la segunda mano mientras pulsas la primera."), slowTip("e", after: "j"))
var slowPair = KeyStats()
slowPair.learn(timedHits("e", times(0.1, 100)) + timedHits("e", after: "d", times(0.2, 20)))
assert(slowPair.slowKeys.isEmpty && slowPair.slowPairs == ["de"] && slowPair.weight()(Quote(text: "de e")) == 8.5, "slow pair \(slowPair.slowKeys) \(slowPair.slowPairs)")

// A letter composed with a dead key takes two presses, so it has no time and is never slow; ñ has its own key.
var deadKeys = KeyStats()
deadKeys.learn(timedHits("a", times(0.1, 100) + times(0.2, 100)) + timedHits("á", after: "t", times(0.3, 40)) + timedHits("Ü", times(0.3, 40)) + timedHits("ñ", times(0.14, 40)))
assert(deadKeys.slowKeys.isEmpty && deadKeys.slowPairs.isEmpty && deadKeys.slowness("á") == nil && deadKeys.slowness("ñ") != nil && deadKeys.missRate("á") == 0,
    "dead keys \(deadKeys.slowKeys) \(deadKeys.slowPairs)")

// Weak keys come first, then slow ones.
var weakAndSlow = KeyStats()
weakAndSlow.learn(timedHits("a", times(0.1, 180)) + strokes("p", typed: "o", count: 10) + timedHits("p", times(0.1, 10)) + timedHits("b", times(0.2, 20)))
assert(weakAndSlow.tips.count == 2 && weakAndSlow.tips[0].hasPrefix("Fallas «P»") && weakAndSlow.tips[1].hasPrefix("Dudas en «B»"), "order \(weakAndSlow.tips)")

// stats.json holds totals only: the counts and the timings, faded like the counts, never a keystroke or a time.
var twice = KeyStats()
for _ in 0..<2 { twice.learn(timedHits("x", after: "w", [0.3])) }
let saved = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(twice)) as! [String: Any]
assert(Set(saved.keys) == ["keys", "pairs", "slips", "keyTimes", "pairTimes"], "top level \(saved.keys)")
let xTime = (saved["keyTimes"] as! [String: [String: Double]])["x"]!
assert(Set(xTime.keys) == ["count", "sum", "squares"] && abs(xTime["count"]! - 1.98) < 1e-9
    && abs(xTime["sum"]! - 0.594) < 1e-9 && abs(xTime["squares"]! - 0.1782) < 1e-9, "timing \(xTime)")
assert((saved["pairTimes"] as! [String: [String: Double]])["wx"] == xTime, "pair timing faded like the key")

// Session learns from each finished round and keeps the key stats next to the history.
let coachURL = tempDir().appendingPathComponent("history.json")
func coachSession() -> Session { Session(history: History(url: coachURL), folder: tempDir(), defaults: freshDefaults()) }
let coached = coachSession()
coached.practice("abc")
for text in ["a", "ax", "a", "ab"] { coached.type(text, now: t0) }
assert(coached.stats == KeyStats(), "nothing is learned before the round ends")
coached.type("abc", now: t0.addingTimeInterval(1))
assert(coached.stats != KeyStats() && coachSession().stats == coached.stats, "stats saved and read back")

// Each round reads stats.json again: a file copied in is learned from, and one that cannot be read (here a folder in its
// place, as a locked file does) is left alone.
let copiedURL = tempDir().appendingPathComponent("history.json"), copiedStats = copiedURL.deletingLastPathComponent().appendingPathComponent("stats.json")
let copying = Session(history: History(url: copiedURL), folder: tempDir(), defaults: freshDefaults())
copying.practice("p")
try! JSONEncoder().encode(stats).write(to: copiedStats)
copying.type("p", now: t0)
assert(copying.stats.missRate("a") == 0, "a file copied in is kept \(copying.stats)")
try! FileManager.default.removeItem(at: copiedStats)
try! FileManager.default.createDirectory(at: copiedStats, withIntermediateDirectories: false)
copying.practice("p")
copying.type("p", now: t0)
var isFolder: ObjCBool = false
assert(FileManager.default.fileExists(atPath: copiedStats.path, isDirectory: &isFolder) && isFolder.boolValue && copying.stats.missRate("a") == 0, "unreadable stats left alone")

// The names in stats.json are its format: a file written with them by hand loads.
let pinnedJSON = #"{"keys":{"a":{"hits":200,"misses":0},"p":{"hits":15,"misses":15}},"pairs":{},"slips":{"p":{"o":15}}}"#
let pinnedURL = tempDir().appendingPathComponent("history.json")
try! Data(pinnedJSON.utf8).write(to: pinnedURL.deletingLastPathComponent().appendingPathComponent("stats.json"))
let pinned = Session(history: History(url: pinnedURL), folder: tempDir(), defaults: freshDefaults())
assert(pinned.stats.missRate("p") == 0.5 && pinned.stats.weakKeys == ["p"], "pinned \(pinned.stats)")
// A file from before the timings (keys, pairs and slips only) loads with every count kept.
let untimedURL = tempDir().appendingPathComponent("stats.json")
try! Data(#"{"keys":{"p":{"hits":1,"misses":2}},"pairs":{"ap":{"hits":1,"misses":0}},"slips":{"p":{"o":2}}}"#.utf8).write(to: untimedURL)
var untimed = KeyStats()
untimed.learn(strokes("p", typed: "o", count: 2) + strokes("p", typed: "p", after: "a", count: 1))
assert(KeyStats(url: untimedURL) == untimed, "untimed \(KeyStats(url: untimedURL))")
// A hand-edited file with zero times loads, and neither the tips nor the Velocidad keycaps divide by zero.
let zeroPairURL = tempDir().appendingPathComponent("stats.json")
try! Data(#"{"keys":{},"pairs":{},"slips":{},"keyTimes":{"e":{"count":20,"sum":0,"squares":0},"a":{"count":100,"sum":10,"squares":1}},"pairTimes":{"de":{"count":20,"sum":4,"squares":0.8}}}"#.utf8).write(to: zeroPairURL)
assert(KeyStats(url: zeroPairURL).tips == ["Dudas en «A»: tardas un 20% más que en el resto. Va con el meñique izquierdo; practícala despacio hasta que salga sola."], "a pair is not slower than a key with no time: \(KeyStats(url: zeroPairURL).tips)")
let zeroAllURL = tempDir().appendingPathComponent("stats.json")
try! Data(#"{"keys":{},"pairs":{},"slips":{},"keyTimes":{"a":{"count":20,"sum":0,"squares":0}}}"#.utf8).write(to: zeroAllURL)
assert(KeyStats(url: zeroAllURL).slowness("a") == nil, "no overall time, no slowness")

// newRound weighs the quotes with the stats: the one full of the weak key comes first in 31 of 32 rounds, not in half.
// Each round holds exactly one quote: two would pass the 300-character cap.
let drills = ["p", "a"].map { Quote(text: String(repeating: $0, count: 150)) }
let drill = Collection(id: "drill", name: "Drill", es: drills, en: drills)
var weakFirst = 0
for _ in 0..<40 {
    pinned.choose(drill)
    if pinned.round.target.hasPrefix("p") { weakFirst += 1 }
}
assert(weakFirst >= 30, "weak quote first in \(weakFirst) of 40 rounds")

// Session shows the graduation on the round that earns it, and nothing on the next one.
let progressURL = tempDir().appendingPathComponent("history.json")
try! JSONEncoder().encode(weakP).write(to: progressURL.deletingLastPathComponent().appendingPathComponent("stats.json"))
let progressing = Session(history: History(url: progressURL), folder: tempDir(), defaults: freshDefaults())
for round in 0..<2 {
    progressing.practice(String(repeating: "p", count: 60))
    for n in 1...60 { progressing.type(String(repeating: "p", count: n), now: t0.addingTimeInterval(Double(n))) }
    assert(progressing.progress == (round == 0 ? "«P» ya no es una tecla débil." : nil), "round \(round): \(String(describing: progressing.progress))")
}

// A stats file that cannot be used (unreadable, or counts the app never writes) starts empty.
let statsURL = coachURL.deletingLastPathComponent().appendingPathComponent("stats.json")
for broken in ["nope", pinnedJSON.replacingOccurrences(of: #""misses":15"#, with: #""misses":-15"#),
    pinnedJSON.replacingOccurrences(of: #""pairs":{}"#, with: #""pairs":{},"keyTimes":{"p":{"count":2,"sum":-1,"squares":1}}"#)] {
    try! Data(broken.utf8).write(to: statsURL)
    assert(coachSession().stats == KeyStats(), "broken stats: \(broken)")
}

// Ghost (S7, S9, S10): where the recent pace would be since the first keystroke, as a fraction of the bar.
assert(ghostFraction(pace: 60, seconds: 10, length: 300) == 50.0 / 300, "60 wpm for 10 s is 50 of 300 characters")
assert(ghostFraction(pace: 60, seconds: 100, length: 300) == 1, "the ghost stops at the end of the bar")
assert(ghostFraction(pace: nil, seconds: 10, length: 300) == nil, "no pace, no ghost")

// The session's ghost: no pace with an empty history, the recent WPM before the round otherwise, nothing before the
// first keystroke. The switch is on by default and saved under `ghost`.
let ghostDefaults = freshDefaults()
let noPace = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: ghostDefaults)
assert(noPace.showsGhost && ghostDefaults.object(forKey: "ghost") == nil, "the ghost is on by default")
noPace.practice("hola mundo")
noPace.type("h", now: t0)
assert(noPace.ghost(now: t0.addingTimeInterval(10)) == nil, "an empty history has no ghost")
noPace.showsGhost = false
assert(!Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: ghostDefaults).showsGhost,
       "the switch is saved")
let paced = Session(history: seeded([(.es, 60)]), folder: tempDir(), defaults: freshDefaults())
paced.practice(String(repeating: "a", count: 300))
assert(paced.ghost(now: t0) == nil, "no ghost before the first keystroke")
paced.type("a", now: t0)
assert(paced.ghost(now: t0.addingTimeInterval(10)) == 50.0 / 300, "S10: one sixth of the bar")
paced.showsGhost = false
assert(paced.ghost(now: t0.addingTimeInterval(10)) == nil, "the switch off hides the ghost")

// The sliding caret switch (S11, D2): on by default, saved under `smoothCaret`.
let caretDefaults = freshDefaults()
let caretSession = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: caretDefaults)
assert(caretSession.smoothCaret && caretDefaults.object(forKey: "smoothCaret") == nil, "the sliding caret is on by default")
caretSession.smoothCaret = false
assert(!Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: caretDefaults).smoothCaret,
       "the caret switch is saved")

// KeyInput turns the panel's keystrokes into the round's text. It keeps no text of its own: here the text lives in
// `field`, as it lives in the round in the app. AppKit calls these methods for the keys it gets.
var field = ""
let keyInput = KeyInput(text: { field }, onChange: { field = $0 })
let atCaret = NSRange(location: NSNotFound, length: 0) // AppKit names no range: the text goes where the caret is
keyInput.insertText("h", replacementRange: atCaret)
keyInput.insertText("ola", replacementRange: atCaret)
assert(field == "hola", "typed characters go at the end: \(field)")
keyInput.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
assert(field == "hol", "⌫ deletes the last character: \(field)")
field = "año👍🏽"
keyInput.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
assert(field == "año", "⌫ deletes a whole emoji, not a piece of it: \(field)")
field = "hola mundo cruel"
keyInput.doCommand(by: #selector(NSResponder.deleteWordBackward(_:)))
assert(field == "hola mundo ", "⌥⌫ deletes back to the start of the word: \(field)")
keyInput.doCommand(by: #selector(NSResponder.moveLeft(_:)))
keyInput.insertText("!", replacementRange: atCaret)
assert(field == "hola mundo !", "a move changes nothing: the caret stays at the end: \(field)")
keyInput.doCommand(by: #selector(NSResponder.deleteToBeginningOfLine(_:)))
assert(field == "", "⌘⌫ deletes the whole text: \(field)")

// A dead key composes like in a text field: the accent waits outside the round, and the accented letter arrives as
// one keystroke (measured as today's hidden field did it: ´ then á gives [má], never [m´] in between).
let composing = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: freshDefaults())
composing.practice("más ola")
let accents = KeyInput(text: { composing.round.typed }, onChange: { composing.type($0, now: t0) })
accents.insertText("m", replacementRange: atCaret)
accents.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
assert(composing.round.typed == "m" && accents.hasMarkedText(), "a pending accent is not typed yet: \(composing.round.typed)")
accents.insertText("á", replacementRange: atCaret)
assert(composing.round.typed == "má" && !accents.hasMarkedText() && composing.round.errors == 0 && composing.round.strokes.count == 2,
       "the composed letter is one right keystroke: \(composing.round.typed), \(composing.round.strokes.count) strokes")
// A key the panel handles itself (Tab, Enter, Esc) ends a pending accent, so the next round starts clean.
accents.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
composing.practice("ola")
accents.discardComposition()
accents.insertText("o", replacementRange: atCaret)
assert(composing.round.typed == "o" && !accents.hasMarkedText(), "the new round starts clean: \(composing.round.typed)")
// So does a round started any other way: a click on Otra ronda, the language or a collection, or the shortcut.
let restarted = KeyInput(text: { composing.round.typed }, round: { composing.roundNumber }, onChange: { composing.type($0, now: t0) })
restarted.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
composing.newRound()
RunLoop.main.run(until: Date().addingTimeInterval(0.05))
assert(!restarted.hasMarkedText(), "a new round ends a pending accent, however it starts")
// An accent that composes with nothing arrives with the letter; a cancelled one never arrives; one AppKit ends is typed as it is.
field = "es"
keyInput.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
keyInput.insertText("´t", replacementRange: atCaret)
assert(field == "es´t", "accent then consonant: \(field)")
keyInput.setMarkedText("¨", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
keyInput.setMarkedText("", selectedRange: NSRange(location: 0, length: 0), replacementRange: atCaret)
assert(field == "es´t" && !keyInput.hasMarkedText(), "a cancelled accent is gone: \(field)")
keyInput.setMarkedText("^", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
keyInput.unmarkText()
assert(field == "es´t^" && !keyInput.hasMarkedText(), "an accent AppKit ends is typed as it is: \(field)")
// The accent menu of a key held down replaces the letter typed before it.
field = "cafe"
keyInput.insertText("é", replacementRange: NSRange(location: 3, length: 1))
assert(field == "café", "the accent menu replaces the letter held down: \(field)")
// A replacement while an accent is pending takes the accent away too: only what AppKit sends arrives.
field = "caf"
keyInput.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
keyInput.insertText("é", replacementRange: NSRange(location: 2, length: 1))
assert(field == "caé" && !keyInput.hasMarkedText(), "a replacement drops the pending accent: \(field)")
field = "café"
// ⌃⌫ takes the accent off the last letter, or deletes it when it has none.
keyInput.doCommand(by: #selector(NSResponder.deleteBackwardByDecomposingPreviousCharacter(_:)))
assert(field == "cafe", "⌃⌫ on an accented letter: \(field)")
keyInput.doCommand(by: #selector(NSResponder.deleteBackwardByDecomposingPreviousCharacter(_:)))
assert(field == "caf", "⌃⌫ on a plain letter: \(field)")

// What AppKit asks to place the accent menu and an input method: the text with what is composing after it, and the
// caret at the end.
field = "hola"
assert(keyInput.selectedRange() == NSRange(location: 4, length: 0), "the caret is at the end: \(keyInput.selectedRange())")
assert(keyInput.markedRange().location == NSNotFound, "nothing composing: \(keyInput.markedRange())")
keyInput.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: atCaret)
assert(keyInput.markedRange() == NSRange(location: 4, length: 1) && keyInput.selectedRange() == NSRange(location: 5, length: 0),
       "the composing text comes after the typed text: \(keyInput.markedRange())")
var cut = NSRange()
assert(keyInput.attributedSubstring(forProposedRange: NSRange(location: 2, length: 10), actualRange: &cut)?.string == "la´"
       && cut == NSRange(location: 2, length: 3), "a range past the end is cut to the text: \(cut)")
keyInput.discardComposition()
// VoiceOver reads it as the text field it replaces.
assert(keyInput.isAccessibilityElement() && keyInput.accessibilityRole() == .textField && keyInput.accessibilityValue() as? String == "hola",
       "accessibility: \(String(describing: keyInput.accessibilityValue()))")

// The progress bar's gradient passes through the color SwiftUI puts halfway between pink and neon (read from the
// gradient layer SwiftUI itself builds): the middle in Oklab, which is not the middle in sRGB (0.934, 0.456, 0.535).
let barPink = Color.Resolved(red: 0xF4 / 255, green: 0x97 / 255, blue: 0xA9 / 255), barNeon = Color.Resolved(red: 0xE8 / 255, green: 0x3A / 255, blue: 0x59 / 255)
let halfway = barPink.perceptualMix(barNeon, 0.5)
assert(abs(halfway.red - 0.9399) < 0.0005 && abs(halfway.green - 0.4305) < 0.0005 && abs(halfway.blue - 0.5052) < 0.0005, "Oklab middle: \(halfway)")
let ends = (barPink.perceptualMix(barNeon, 0), barPink.perceptualMix(barNeon, 1))
assert(abs(ends.0.green - barPink.green) < 0.0005 && abs(ends.1.green - barNeon.green) < 0.0005, "the mix starts and ends on its two colors")

// The card is built again when the collection picker closes. With the round under way its feed ticks from the start, so WPM
// and the ghost go on without waiting for a key.
final class TickCounter: NSView, RoundFollower {
    var ticks = 0
    func follow(tick: Bool) { if tick { ticks += 1 } }
}
let resumed = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: freshDefaults())
resumed.visible = true
let ticks = TickCounter()
var roundFeed = RoundFeed(session: resumed)
roundFeed.add(ticks)
RunLoop.main.run(until: Date().addingTimeInterval(0.7))
assert(ticks.ticks == 0, "no ticks before the first key: \(ticks.ticks)")
resumed.type(String(resumed.round.target.prefix(1)))
roundFeed = RoundFeed(session: resumed)
roundFeed.add(ticks)
RunLoop.main.run(until: Date().addingTimeInterval(0.7))
assert(ticks.ticks > 0, "a feed made with the round under way ticks")
resumed.visible = false
ticks.ticks = 0
RunLoop.main.run(until: Date().addingTimeInterval(0.7))
assert(ticks.ticks == 0, "no ticks while hidden: \(ticks.ticks)")

// Ranking: a finished round is sent only with a name, from a built-in collection and with 95 % accuracy or more.
let rankDevice = UUID().uuidString
func rankScore(_ name: String, _ collection: String = "general", accuracy: Double = 1) -> Leaderboard.Score? {
    Leaderboard.score(name: name, collection: collection, device: rankDevice,
                      result: RoundResult(date: t0, lang: .en, wpm: 72.4, accuracy: accuracy, seconds: 30))
}
assert(rankScore("") == nil && rankScore("  \n ") == nil, "no name, no score")
// The server's name rule, in Unicode scalars: 1–24, no control (Cc) or format (Cf) characters.
assert(rankScore(String(repeating: "a", count: 23) + "🇪🇸") == nil, "25 scalars")
assert(rankScore(String(repeating: "a", count: 24))?.name == String(repeating: "a", count: 24), "24 scalars count")
assert(rankScore("Ai\ttor") == nil && rankScore("\u{200B}") == nil && rankScore("Ai\u{202E}tor") == nil, "Cc and Cf refused")
assert(rankScore("Aitor", "file:Mine.json") == nil && rankScore("Aitor", "test") == nil, "user collections never count")
assert(rankScore("Aitor", accuracy: 0.949) == nil, "under 95 %")
assert(rankScore("Aitor", accuracy: 0.95) != nil, "95 % counts")
assert(rankScore("  Aitor ", "art-of-war", accuracy: 0.97)
       == Leaderboard.Score(device: rankDevice, name: "Aitor", lang: "en", collection: "art-of-war", wpm: 72.4, accuracy: 0.97),
       "built-in round sent with the trimmed name: \(String(describing: rankScore("  Aitor ", "art-of-war", accuracy: 0.97)))")
let rankBody = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(rankScore("Aitor")!)) as! [String: Any]
assert(Set(rankBody.keys) == ["device", "name", "lang", "collection", "wpm", "accuracy"], "POST body keys \(rankBody.keys)")

// Session sends through the injected closure, only with a name, and keeps one device id. A missing name is a random one,
// so rounds count from the first; an emptied name stays empty.
let rankDefaults = freshDefaults()
rankDefaults.removeObject(forKey: "rankingName")
var sent: [Leaderboard.Score] = []
func rankRound(_ defaults: UserDefaults) {
    let s = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: defaults,
                    send: { sent.append($0) })
    s.choose(.general)
    let text = s.round.target
    s.type(String(text.prefix(1)), now: t0)
    s.type(text, now: t0.addingTimeInterval(30))
    assert(s.result != nil, "the round finished")
}
let outDefaults = freshDefaults()
outDefaults.set("", forKey: "rankingName")
rankRound(outDefaults)
assert(sent.isEmpty && outDefaults.object(forKey: "rankingDevice") == nil, "no name: nothing sent, no device id")
assert(Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: outDefaults)
    .rankingName == "", "an emptied name stays empty")
let named = Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: rankDefaults)
let random = named.rankingName
assert(random.range(of: "^RandomUser-[0-9A-F]{8}$", options: .regularExpression) != nil, "a random name by default: \(random)")
assert(Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: rankDefaults)
    .rankingName == random, "the random name persists")
rankRound(rankDefaults)
assert(sent.count == 1 && sent[0].name == random, "the first round is sent under the random name \(sent)")
sent = []
named.rankingName = " Aitor "
assert(rankDefaults.string(forKey: "rankingName") == " Aitor ", "the name is saved")
assert(Session(history: History(url: tempDir().appendingPathComponent("history.json")), folder: tempDir(), defaults: rankDefaults)
    .rankingName == " Aitor ", "the name persists")
rankRound(rankDefaults)
let device = rankDefaults.string(forKey: "rankingDevice")
assert(sent.count == 1 && device.flatMap(UUID.init(uuidString:)) != nil, "one score, device id created \(sent)")
assert(sent[0].device == device && sent[0].name == "Aitor" && sent[0].lang == named.lang.rawValue && sent[0].collection == "general"
    && sent[0].accuracy == 1 && sent[0].wpm > 0, "score fields \(sent[0])")
rankRound(rankDefaults)
assert(sent.count == 2 && sent[1].device == device && rankDefaults.string(forKey: "rankingDevice") == device, "device id reused")

// The GET body of the server decodes into the top rows and the device's own row.
let board = try! JSONDecoder().decode(Leaderboard.Board.self, from: Data("""
{"top": [{"rank": 1, "name": "Aitor", "wpm": 72.4, "accuracy": 0.97, "date": "2026-12-13T10:00:00.000Z", "mine": true}],
 "me": {"rank": 21, "name": "Yo", "wpm": 30, "accuracy": 0.96, "date": "2026-12-13T10:00:00.000Z", "mine": true}}
""".utf8))
assert(board.top.count == 1 && board.top[0].rank == 1 && board.top[0].name == "Aitor" && board.top[0].wpm == 72.4
    && board.top[0].mine && board.me?.rank == 21, "board \(board)")
let noMe = try! JSONDecoder().decode(Leaderboard.Board.self, from: Data(#"{"top": [], "me": null}"#.utf8))
assert(noMe.top.isEmpty && noMe.me == nil, "empty board")

for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
print("self-check OK")
