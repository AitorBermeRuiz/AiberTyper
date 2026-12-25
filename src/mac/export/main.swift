// Writes the data the Windows port shares with the Mac app into src/windows/shared/, using the Swift code as the reference:
// the built-in collections, the Unicode tables Collection.parse relies on, and test vectors the Go tests replay.
// Run it through src/mac/export-shared.sh; CI fails when the committed files are out of date.
import Foundation

let out = URL(fileURLWithPath: CommandLine.arguments[1])

func write<T: Encodable>(_ value: T, _ name: String) {
    let e = JSONEncoder()
    e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try! e.encode(value).write(to: out.appendingPathComponent(name))
}

// Built-in collections.
struct SharedCollection: Encodable { var id: String; var name: String; var es: [Quote]; var en: [Quote] }
write(Collection.builtIn.map { SharedCollection(id: $0.id, name: $0.name, es: $0.es, en: $0.en) }, "collections.json")

// Scalar ranges for the rules Go has no exact equivalent for.
func ranges(_ test: (Unicode.Scalar) -> Bool) -> [[UInt32]] {
    var result: [[UInt32]] = []
    for value in UInt32(0)...0x10FFFF {
        guard let scalar = Unicode.Scalar(value), test(scalar) else { continue }
        if let last = result.last, last[1] == value - 1 { result[result.count - 1][1] = value } else { result.append([value, value]) }
    }
    return result
}
struct UnicodeTables: Encodable { var wide: [[UInt32]]; var whitespace: [[UInt32]] }
write(UnicodeTables(wide: ranges(Collection.isWide), whitespace: ranges { Character($0).isWhitespace }), "unicode.json")

// Test vectors: inputs and what the Swift code returns for them.
struct Pair: Encodable { var lower: Int; var upper: Int; init(_ r: Range<Int>) { lower = r.lowerBound; upper = r.upperBound } }
struct CharsCase: Encodable { var wpm: Double; var seconds: Double; var out: Int }
/// `out` is ghostFraction; a nil pace is an empty history.
struct GhostCase: Encodable { var pace: Double?; var seconds: Double; var length: Int; var out: Double? }
struct WrapCase: Encodable { var text: String; var width: Int; var out: [Pair] }
struct WindowCase: Encodable { var lines: [Pair]; var cursor: Int; var before: Int?; var focus: Pair; var after: Int? }
struct Run: Encodable { var range: Pair; var mark: String }
struct RunsCase: Encodable { var target: String; var typed: String; var range: Pair; var out: [Run] }
struct Score: Encodable { var wpm: Double; var accuracy: Double; var seconds: Double? }
struct Step: Encodable {
    var text: String; var t: Double
    var result: Score?; var typed: String; var errors: Int; var correct: Int; var source: String?; var live: Score?
}
/// A `Round.Stroke`; `previous`, `next` and `time` are left out when nil.
struct StrokeCase: Encodable { var expected: String; var typed: String; var previous: String?; var next: String?; var time: Double? }
/// `strokes`, `speeds` and `consistency` are the round's after the last step.
struct RoundCase: Encodable {
    var name: String; var quotes: [Quote]; var steps: [Step]
    var strokes: [StrokeCase] = []; var speeds: [Double] = []; var consistency: Double?
}
struct ParseCase: Encodable { var json: String; var name: String?; var quotes: [Quote]?; var skipped: Int?; var error: String? }
struct ContainsCase: Encodable { var hay: String; var needle: String; var out: Bool }
/// Dates are Unix seconds; `perDay` keys are the days in `timeZone` (yyyy-MM-dd).
struct StreakCase: Encodable {
    var timeZone: String; var rounds: [Int]; var now: Int
    var streak: Int; var best: Int; var today: Int; var perDay: [String: Int]
}
/// A round tried against a history: `out` is History.record of the round's language, `record` what Session.type sets.
struct RecordCase: Encodable { var langs: [Lang]; var wpms: [Double]; var lang: Lang; var wpm: Double; var out: Double?; var record: Bool }
/// A day of round results in `timeZone` (Unix seconds): `count` of them, all the same language, WPM and accuracy.
struct AchievementDay: Encodable { var date: Int; var count: Int; var lang: Lang; var wpm: Double; var accuracy: Double }
/// `out` is History.earned of the rounds the days hold.
struct EarnedCase: Encodable { var name: String; var date: Int }
struct AchievementCase: Encodable { var timeZone: String; var days: [AchievementDay]; var out: [EarnedCase] }
struct Vectors: Encodable {
    var maxChars: Int; var dailyGoal: Int
    var charsFor: [CharsCase]; var ghost: [GhostCase]; var wrapLines: [WrapCase]; var lineWindow: [WindowCase]; var markRuns: [RunsCase]
    var rounds: [RoundCase]; var parse: [ParseCase]; var contains: [ContainsCase]; var streaks: [StreakCase]; var records: [RecordCase]
    var achievements: [AchievementCase]
}

let stoic = Collection.stoic.es, general = Collection.general.en
let charsCases = [(40.0, 90.0), (40, 30), (20, 90), (73.5, 47.2), (120, 60)].map { CharsCase(wpm: $0, seconds: $1, out: charsFor(wpm: $0, seconds: $1)) }
let ghostInputs: [(Double?, Double, Int)] = [(60, 10, 300), (60, 100, 300), (nil, 10, 300), (40, 0, 100), (73.5, 12.3, 250), (60, 10, 0)]
let ghostCases = ghostInputs.map { GhostCase(pace: $0, seconds: $1, length: $2, out: ghostFraction(pace: $0, seconds: $1, length: $2)) }

var wrapInputs: [(String, Int)] = [("aaa bbb ccc", 7), ("aaaaaaaaaa", 4), ("ab", 7), ("", 5), ("a  b   c", 2), ("uno dos", 3)]
for width in [10, 37, 41, 50] {
    wrapInputs.append((stoic.prefix(6).map(\.text).joined(separator: " "), width))
    wrapInputs.append((general.prefix(4).map(\.text).joined(separator: " "), width))
}
let wrapCases = wrapInputs.map { WrapCase(text: $0, width: $1, out: wrapLines($0, width: $1).map(Pair.init)) }

let six = (0..<6).map { $0 * 10..<($0 + 1) * 10 }
var windowCases: [WindowCase] = []
for (lines, cursors) in [(six, [0, 9, 10, 25, 35, 51, 60]), ([0..<5, 5..<9], [0, 6, 9]), ([], [0]), ([0..<4], [0, 4])] {
    for cursor in cursors {
        let w = lineWindow(lines, cursor: cursor)
        windowCases.append(WindowCase(lines: lines.map(Pair.init), cursor: cursor, before: w.before, focus: Pair(w.focus), after: w.after))
    }
}

let runsInputs: [(String, String, Range<Int>)] = [
    ("abcdefgh", "abXdY", 1..<8), ("abcd", "abcd", 0..<4), ("abcd", "", 2..<4), ("abcd", "xy", 0..<4), ("añ é", "añx", 0..<4),
]
let runsCases = runsInputs.map { target, typed, range in
    RunsCase(target: target, typed: typed, range: Pair(range), out: markRuns(Array(target), typed: Array(typed), in: range).map {
        Run(range: Pair($0.range), mark: "\($0.mark)")
    })
}

/// Types `steps` (field text, seconds from the start) into a fresh round, recording what Round reports after each.
func roundCase(_ name: String, _ quotes: [Quote], _ steps: [(String, Double)]) -> RoundCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var round = Round(quotes: quotes)
    var c = RoundCase(name: name, quotes: quotes, steps: steps.map { text, t in
        let now = t0.addingTimeInterval(t)
        let result = round.type(text, now: now)
        return Step(text: text, t: t, result: result.map { Score(wpm: $0.wpm, accuracy: $0.accuracy, seconds: $0.seconds) },
                    typed: round.typed, errors: round.errors, correct: round.correct, source: round.source,
                    live: round.live(now: now).map { Score(wpm: $0.wpm, accuracy: $0.accuracy) })
    })
    c.strokes = round.strokes.map {
        StrokeCase(expected: String($0.expected), typed: String($0.typed), previous: $0.previous.map(String.init), next: $0.next.map(String.init), time: $0.time)
    }
    c.speeds = round.speeds()
    c.consistency = round.consistency
    return c
}

/// A typist with a fixed seed: mostly right, sometimes wrong, sometimes fixing the mistake with backspace.
func simulated(_ quotes: [Quote], seed: UInt64) -> [(String, Double)] {
    var state = seed
    func next() -> Int { state = state &* 6364136223846793005 &+ 1442695040888963407; return Int(state >> 33) }
    let target = Array(quotes.map(\.text).joined(separator: " "))
    var typed: [Character] = [], steps: [(String, Double)] = [], t = 0.0
    while typed.count < target.count {
        t += Double(next() % 400 + 80) / 1000
        if next() % 12 == 0 {
            typed.append("#")
            steps.append((String(typed), t))
            if next() % 2 == 0 { typed.removeLast(); t += 0.2; steps.append((String(typed), t)) }
        } else {
            typed.append(target[typed.count])
            steps.append((String(typed), t))
        }
    }
    return steps
}

let rounds = [
    roundCase("score", [Quote(text: "hola mundo")], [("hola mund", 0), ("hola mundx", 6), ("hola mundo", 7)]),
    roundCase("corrected", [Quote(text: "añ")], [("x", 0), ("", 0), ("a", 0), ("añ", 1)]),
    roundCase("dead key", [Quote(text: "á")], [("´", 0), ("á", 1)]),
    roundCase("dead key wrong", [Quote(text: "ab")], [("a", 0), ("´", 1), ("é", 2), ("ab", 3)]),
    roundCase("overflow", [Quote(text: "abc")], [("abcdef", 2)]),
    roundCase("sources", Array(stoic.prefix(3)), [(String(stoic[0].text.prefix(10)), 1), (stoic[0].text + " ", 5), (stoic[0].text + " " + stoic[1].text + " x", 9)]),
    roundCase("pause", [Quote(text: "hola mundo")], [("h", 0), ("ho", 0.15), ("hol", 0.31), ("hola", 2.9), ("hola ", 3.05), ("hola m", 7.7), ("hola mu", 8.1)]),
    roundCase("deletion", [Quote(text: "abcdefghij")], [("a", 0), ("ab", 0.5), ("abc", 1), ("abcd", 1.5), ("abcde", 2), ("abc", 3.1), ("abcd", 4.1)]),
    roundCase("simulated stoic", Array(stoic.suffix(2)), simulated(Array(stoic.suffix(2)), seed: 7)),
    roundCase("simulated general", Array(general.prefix(2)), simulated(Array(general.prefix(2)), seed: 42)),
]

let tooLong = String(repeating: "x", count: Collection.maxChars + 1)
let parseInputs = [
    #"{"name": " Programación ", "quotes": [{"text": " Talk is cheap. ", "source": "Linus Torvalds"}, {"text": "Sin fuente."}]}"#,
    #"{"name": "A", "quotes": [{"text": "ok"}, {"text": "  "}, {"text": "\#(tooLong)"}]}"#,
    #"{"name": "W", "quotes": [{"text": "a\n\tb  c"}, {"text": "hola 😀"}, {"text": "日本"}, {"text": "한국"}, {"text": "カナ"}, {"text": "ＡＢ"}, {"text": "te ❤️"}, {"text": "ojo ⚠️"}, {"text": "te ❤ sí"}, {"text": "fin de　línea"}]}"#,
    #"{"name": "S", "quotes": [{"text": "con fuente nula", "source": null}], "extra": 1}"#,
    #"{"name": "  ", "quotes": [{"text": "a"}]}"#,
    #"{"name": "Vacía", "quotes": []}"#,
    #"{"name": "Larga", "quotes": [{"text": "\#(tooLong)"}]}"#,
    #"{"quotes": [{"text": "sin nombre"}]}"#,
    #"{"name": "Sin frases"}"#,
    #"{"name": "Sin texto", "quotes": [{"source": "x"}]}"#,
    #"{"NAME": "Mayúsculas", "QUOTES": [{"TEXT": "claves"}]}"#,
    #"{"name": 5, "quotes": []}"#,
    #"["no", "es", "objeto"]"#,
    "not json",
    "",
]
let parseCases = parseInputs.map { json -> ParseCase in
    do {
        let p = try Collection.parse(Data(json.utf8), id: "file:x.json")
        return ParseCase(json: json, name: p.collection.name, quotes: p.collection.es, skipped: p.skipped)
    } catch {
        return ParseCase(json: json, error: error.localizedDescription)
    }
}

let containsInputs = [
    ("Estoicismo", "est"), ("Estoicismo", "EST"), ("Programación", "programacion"), ("Programacion", "ación"), ("El arte de la guerra", "ARTE DE"),
    ("Libros de culto", "x"), ("Cine", ""), ("Pingüino", "pinguino"), ("Ñandú", "nandu"), ("niño", "NIÑO"), ("Çava", "ca"), ("node.js", "node.js"),
    ("Ærø", "aero"), ("straße", "STRASSE"), ("İstanbul", "istanbul"), ("Œuvre", "oeuvre"), ("Crème brûlée", "creme brulee"), ("Zoë", "zoe"),
]
let containsCases = containsInputs.map { ContainsCase(hay: $0, needle: $1, out: $1.isEmpty || $0.localizedStandardContains($1)) }

// Streaks in Madrid, which has real daylight-saving days: 29 March 2026 is 23 hours long, 25 October 25.
var madrid = Calendar(identifier: .gregorian)
madrid.timeZone = TimeZone(identifier: "Europe/Madrid")!
func at(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    madrid.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}
let dayFormat = DateFormatter()
dayFormat.locale = Locale(identifier: "en_US_POSIX")
dayFormat.calendar = madrid
dayFormat.timeZone = madrid.timeZone
dayFormat.dateFormat = "yyyy-MM-dd"
let mon = at(11, 30), tue = at(12, 1), wed = at(12, 2), thu = at(12, 3), fri = at(12, 4) // 30 Nov 2026 is a Monday
let streakInputs: [([Date], Date)] = [
    ([mon, tue, wed], wed), ([mon, tue], at(12, 2, 9)), ([mon], wed), ([at(11, 30, 23, 59), at(12, 1, 0, 1)], tue),
    ([mon, tue, thu, fri], fri), ([fri], fri), ([], fri), ([at(11, 2), at(11, 3), at(11, 4), at(11, 5), thu, fri], fri),
    ([at(3, 28, 23, 30), at(3, 29, 23, 30), at(3, 30, 0, 30)], at(3, 30, 10)),
    ([at(10, 24, 0, 30), at(10, 25, 23, 30), at(10, 26, 0, 30)], at(10, 26, 10)),
    ([at(3, 29, 0, 30), at(3, 29, 23, 30)], at(3, 29, 12)),
    ([at(12, 3, 23, 59), at(12, 4, 0, 1), at(12, 4, 9), at(12, 4, 23, 59), at(12, 5, 0, 0)], fri),
]
let streakCases = streakInputs.map { dates, now in
    let rounds = dates.map { RoundResult(date: $0, lang: .es, wpm: 40, accuracy: 1, seconds: 30) }
    let perDay = History.roundsPerDay(rounds, calendar: madrid).map { (dayFormat.string(from: $0.key), $0.value) }
    return StreakCase(timeZone: madrid.timeZone.identifier, rounds: dates.map { Int($0.timeIntervalSince1970) }, now: Int(now.timeIntervalSince1970),
                      streak: History.streak(rounds, calendar: madrid, now: now), best: History.bestStreak(rounds, calendar: madrid),
                      today: History.roundsToday(rounds, calendar: madrid, now: now), perDay: Dictionary(uniqueKeysWithValues: perDay))
}

// The table of S1: a round is a record only when its WPM beats every earlier round of its language. The last one
// starts from an empty history.
let recordInputs: [([Lang], [Double], Lang, Double)] = [
    ([.es, .es, .en], [60, 72, 40], .en, 45),
    ([.es, .es, .en], [60, 72, 40], .es, 70),
    ([.es, .es], [60, 72], .en, 45),
    ([.es, .es], [60, 72], .es, 72),
    ([], [], .es, 50),
]
let recordCases = recordInputs.map { langs, wpms, lang, wpm in
    let rounds = zip(langs, wpms).map { RoundResult(date: Date(timeIntervalSince1970: 0), lang: $0, wpm: $1, accuracy: 1, seconds: 30) }
    let best = History.record(rounds, lang: lang)
    return RecordCase(langs: langs, wpms: wpms, lang: lang, wpm: wpm, out: best, record: best.map { wpm > $0 } ?? false)
}

// Achievements: the boundaries of S6 and D2, each with the date of the round that earned it.
func day(_ date: Date, _ count: Int = 1, _ lang: Lang = .es, _ wpm: Double = 40, _ accuracy: Double = 0.95) -> AchievementDay {
    AchievementDay(date: Int(date.timeIntervalSince1970), count: count, lang: lang, wpm: wpm, accuracy: accuracy)
}
let achievementInputs: [[AchievementDay]] = [
    [],
    [day(mon)],
    [day(mon, 99)],
    [day(mon, 100)],
    [day(mon, 1, .es, 40, 0.999)],
    [day(mon, 1, .es, 40, 1)],
    [day(mon, 1, .es, 49.4)],
    [day(mon, 1, .es, 49.5)],
    [day(mon, 1, .es, 59.5)],
    [day(mon, 1, .es, 100)],
    [day(mon), day(tue, 1, .en)],
    ((0..<6).map { day(at(11, 30 + $0)) }),
    ((0..<7).map { day(at(11, 30 + $0)) }),
    ((0..<30).map { day(at(11, 30 + $0)) }),
    ((0..<7).map { day(at(3, 25 + $0)) }), // 29 March 2026 is 23 hours long
    ((0..<6).map { day(at(3, 25 + $0)) } + [day(at(3, 31, 9)), day(at(3, 31, 20))]),
    ((0..<4).map { day(at(3, 20 + $0)) } + (0..<7).map { day(at(4, 1 + $0)) }),
    [day(mon, 1, .es, 82, 1)],
]
let achievementCases = achievementInputs.map { days in
    let rounds = days.flatMap { d in (0..<d.count).map { _ in
        RoundResult(date: Date(timeIntervalSince1970: TimeInterval(d.date)), lang: d.lang, wpm: d.wpm, accuracy: d.accuracy, seconds: 30)
    } }
    let earned = History.earned(rounds, calendar: madrid).map { EarnedCase(name: $0.achievement.name, date: Int($0.date.timeIntervalSince1970)) }
    return AchievementCase(timeZone: madrid.timeZone.identifier, days: days, out: earned)
}

write(Vectors(maxChars: Collection.maxChars, dailyGoal: dailyGoal, charsFor: charsCases, ghost: ghostCases, wrapLines: wrapCases, lineWindow: windowCases,
              markRuns: runsCases, rounds: rounds, parse: parseCases, contains: containsCases, streaks: streakCases, records: recordCases,
              achievements: achievementCases), "vectors.json")
// Key stats, in a file of their own: rounds of keystrokes and what KeyStats says after each.
/// `count` equal keystrokes.
struct StrokeRun: Encodable { var expected: String; var typed: String; var previous: String?; var next: String?; var time: Double?; var count: Int }
/// Rates are rounded: the sums behind them run over a dictionary, whose order changes the last bits from run to run.
struct RateOut: Encodable {
    var miss: Double?; var slow: Double?
    init(_ stats: KeyStats, _ key: String) { miss = rounded(stats.missRate(key)); slow = rounded(stats.slowness(key)) }
}
struct StatsRound: Encodable {
    var strokes: [StrokeRun]
    var weakKeys: [String]; var weakPairs: [String]; var slowKeys: [String]; var slowPairs: [String]; var tips: [String]; var progress: String?
    /// `fingers` in the order of `KeyStats.fingerNames`, `hands` left then right.
    var keys: [String: RateOut]; var fingers: [Double?]; var hands: [Double?]; var weights: [String: Double]
}
struct StatsCase: Encodable { var name: String; var rounds: [StatsRound] }
func rounded(_ value: Double?) -> Double? { value.map { ($0 * 1e6).rounded() / 1e6 } }

func run(_ key: Character, _ typed: Character, _ count: Int, after previous: Character? = nil, next: Character? = nil, time: Double? = nil) -> StrokeRun {
    StrokeRun(expected: String(key), typed: String(typed), previous: previous.map { String($0) }, next: next.map { String($0) }, time: time, count: count)
}
func statsCase(_ name: String, _ rounds: [[StrokeRun]]) -> StatsCase {
    var stats = KeyStats()
    return StatsCase(name: name, rounds: rounds.map { runs in
        let before = stats
        stats.learn(runs.flatMap { r in
            Array(repeating: Round.Stroke(expected: Character(r.expected), typed: Character(r.typed), previous: r.previous.map { Character($0) },
                                          next: r.next.map { Character($0) }, time: r.time), count: r.count)
        })
        let keys = Set(runs.map { $0.expected.lowercased() }), weight = stats.weight()
        let texts = ["Papa", "que eq", "abab", "de e", "El murciélago, ÑANDÚ y pingüino.", ""]
        return StatsRound(strokes: runs, weakKeys: stats.weakKeys, weakPairs: stats.weakPairs, slowKeys: stats.slowKeys, slowPairs: stats.slowPairs,
                          tips: stats.tips, progress: stats.progress(since: before),
                          keys: Dictionary(uniqueKeysWithValues: keys.map { ($0, RateOut(stats, $0)) }),
                          fingers: KeyStats.fingerNames.indices.map { rounded(stats.missRate(finger: $0)) },
                          hands: [true, false].map { rounded(stats.missRate(left: $0)) },
                          weights: Dictionary(uniqueKeysWithValues: texts.map { ($0, rounded(weight(Quote(text: $0)))!) }))
    })
}
/// Rounds of random hits, misses and times on a few keys, from a fixed seed.
func simulatedStats(seed: UInt64) -> [[StrokeRun]] {
    var state = seed
    func next(_ n: Int) -> Int { state = state &* 6364136223846793005 &+ 1442695040888963407; return Int(state >> 33) % n }
    let letters = Array("aeosrnlñáp ,T")
    return (0..<4).map { _ in
        (0..<30).map { _ in
            let key = letters[next(letters.count)], miss = next(5) == 0
            return run(key, miss ? letters[next(letters.count)] : key, next(12) + 1, after: next(4) == 0 ? nil : letters[next(5)],
                       next: letters[next(letters.count)], time: next(5) == 0 ? nil : Double(next(400) + 80) / 1000)
        }
    }
}
/// A weak key: always hit wrong, against 200 right keystrokes on another one.
let weakInputs: [(Character, Character, Character?)] = [
    ("o", "l", "l"), ("P", "p", nil), ("á", "a", nil), ("o", "l", nil), ("p", "q", nil), ("p", "P", nil), ("e", "é", nil), ("b", "v", nil), (",", ".", nil),
    ("p", "o", nil), ("t", "y", nil), ("s", "a", nil), ("ñ", "n", nil), ("n", "ñ", nil), ("k", "x", nil), (" ", "n", nil), ("e", " ", nil), ("ü", "u", nil), ("É", "e", nil),
]
let slowInputs: [(Character, Character?)] = [
    ("p", nil), ("s", nil), ("h", nil), ("g", nil), (",", nil), (" ", nil), ("ñ", nil), ("b", nil), ("e", "d"), ("e", "e"), ("e", "s"), ("e", "w"), ("e", "j"), ("y", "n"), (",", "a"),
]
let weakP = [run("a", "a", 180), run("a", "s", 20), run("p", "o", 10), run("p", "p", 10)]
let weakPair = [run("a", "a", 300), run("q", "q", 100, after: "u"), run("q", "w", 12, after: "e"), run("q", "q", 12, after: "e")]
var statsCases = [
    statsCase("not enough, then weak", [[run("a", "a", 200), run("p", "o", 5), run("p", "p", 5)], [run("p", "o", 10), run("p", "p", 10)]]),
    statsCase("even", [[run("a", "a", 90), run("a", "x", 10), run("b", "b", 90), run("b", "x", 10)]]),
    statsCase("key graduates", [weakP, [run("p", "p", 5)], [run("p", "p", 60)], [run("p", "p", 60)]]),
    statsCase("overall rises", [weakP, [run("a", "s", 200)]]),
    statsCase("pair graduates", [weakPair, [run("q", "q", 200, after: "e")]]),
    statsCase("key before pair", [weakP + weakPair, [run("q", "q", 200, after: "e"), run("p", "p", 200)]]),
    statsCase("fingers", [[run("f", "f", 15), run("g", "h", 5), run("á", "a", 10), run("j", "j", 19), run("p", "p", 30), run(" ", "x", 30)]]),
    statsCase("19 timed", [[run("a", "a", 180, time: 0.1), run("b", "b", 19, time: 0.2), run("b", "b", 1)]]),
    statsCase("uneven", [[run("a", "a", 200, time: 0.25), run("b", "b", 10, time: 0.05), run("b", "b", 10, time: 0.55)]]),
    statsCase("weak and slow", [[run("a", "a", 180, time: 0.1), run("p", "o", 10), run("p", "p", 10, time: 0.1), run("b", "b", 20, time: 0.2)]]),
    statsCase("dead keys", [[run("a", "a", 100, time: 0.1), run("a", "a", 100, time: 0.2), run("á", "á", 40, after: "t", time: 0.3), run("a", "á", 10, time: 0.3), run("ñ", "ñ", 40, time: 0.14)]]),
    statsCase("simulated 7", simulatedStats(seed: 7)),
    statsCase("simulated 42", simulatedStats(seed: 42)),
]
for (key, typed, next) in weakInputs {
    statsCases.append(statsCase("weak \(key) as \(typed)", [[run("a", "a", 200), run(key, typed, 20, next: next)]]))
}
for first: Character in ["e", "d", "s", "j"] {
    statsCases.append(statsCase("weak \(first)e", [[run("a", "a", 300), run("e", "e", 100), run("e", "r", 12, after: first), run("e", "e", 12, after: first)]]))
}
for (key, previous) in slowInputs {
    let base = previous == nil ? "a" : key, name = (previous.map { String($0) } ?? "") + String(key)
    statsCases.append(statsCase("slow " + name, [[run(base, base, 100, time: 0.1), run(key, key, 20, after: previous, time: 0.2)]]))
}
write(statsCases, "keystats.json")
print("wrote \(out.path)")
