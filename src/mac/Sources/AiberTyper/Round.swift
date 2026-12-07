import Foundation

/// One attempt at a text: what was typed, every keystroke and the live score. Knows nothing of history or settings.
struct Round {
    /// The quotes that make up `target`, in order.
    let quotes: [Quote]
    let target: String
    private(set) var typed = ""
    /// Wrong keystrokes, including the ones corrected later.
    private(set) var errors = 0
    private var keystrokes = 0
    /// A keystroke typed while everything before it was right: what the target expected, what came,
    /// the target characters around it, and the seconds since the keystroke before it.
    struct Stroke: Equatable {
        var expected: Character, typed: Character
        var previous: Character?, next: Character?
        /// Nil for the first keystroke, after a pause, and for characters that arrived with the one before them.
        var time: Double? = nil
    }
    /// A gap between keystrokes longer than this many seconds is a pause, not a slow key.
    static let pause = 2.0
    /// What `KeyStats` learns from. Keystrokes after an uncorrected error are left out: once the text is
    /// shifted, they say nothing about the keys.
    private(set) var strokes: [Stroke] = []
    /// Target index of the last stroke, so a dead key composing there can update it.
    private var strokeAt = -1
    private var start: Date?
    /// When the field's text last changed: a deletion is a keystroke too.
    private var lastKey: Date?
    private var finished = false
    /// Seconds since `start` and `correct` after each change of the text: the speed curve, in memory only.
    private var samples: [(seconds: Double, correct: Int)] = []

    init(quotes: [Quote] = []) {
        self.quotes = quotes
        target = quotes.map(\.text).joined(separator: " ")
    }

    /// Takes the field's whole text. Returns the final score on the keystroke that completes the round, nil on
    /// every other one; once complete, typing is ignored.
    @discardableResult
    mutating func type(_ text: String, now: Date = Date()) -> (wpm: Double, accuracy: Double, seconds: Double)? {
        guard !finished else { return nil }
        let goal = Array(target)
        let new = Array(text.prefix(goal.count))
        let old = Array(typed)
        if start == nil, !new.isEmpty { start = now }
        // A zero gap is not a keystroke time, and a clock set back gives a negative one that would make stats.json unreadable.
        let gap = lastKey.map { now.timeIntervalSince($0) }.flatMap { $0 > 0 && $0 <= Self.pause ? $0 : nil }
        if new != old { lastKey = now }
        if new.count > old.count {
            let clean = zip(new, goal).prefix { $0 == $1 }.count
            for i in old.count..<new.count {
                keystrokes += 1
                if new[i] != goal[i] { errors += 1 }
                guard i <= clean else { continue }
                strokes.append(Stroke(expected: goal[i], typed: new[i], previous: i > 0 ? goal[i - 1] : nil,
                                      next: i + 1 < goal.count ? goal[i + 1] : nil, time: i == old.count ? gap : nil))
                strokeAt = i
            }
        } else if new.count == old.count, let i = new.indices.last, new[i] != old[i] {
            // A dead key composed in place (´ then á): re-score that keystroke.
            if old[i] != goal[i] { errors -= 1 }
            if new[i] != goal[i] { errors += 1 }
            if strokeAt == i { strokes[strokes.count - 1].typed = new[i] }
        }
        typed = String(new)
        if new != old, let start { samples.append((now.timeIntervalSince(start), correct)) }
        let pendingAccent = new.last.map { "´¨`^~ˆ˜".contains($0) && $0 != goal.last } ?? false
        guard new.count == goal.count, !pendingAccent, let start, let s = live(now: now) else { return nil }
        finished = true
        return (s.wpm, s.accuracy, now.timeIntervalSince(start))
    }

    /// Stats so far; nil until the first keystroke. WPM counts only correct characters; accuracy counts every
    /// keystroke, including corrected mistakes.
    func live(now: Date = Date()) -> (wpm: Double, accuracy: Double)? {
        guard let start else { return nil }
        let seconds = now.timeIntervalSince(start)
        let wpm = seconds > 0 ? Double(correct) / 5 / (seconds / 60) : 0
        let accuracy = keystrokes > 0 ? Double(keystrokes - errors) / Double(keystrokes) : 1
        return (wpm, accuracy)
    }

    /// Seconds since the first keystroke; nil before it.
    func elapsed(now: Date = Date()) -> Double? { start.map { now.timeIntervalSince($0) } }

    /// WPM in equal windows of about 2 s from the first keystroke to the last change; empty before any time passed.
    func speeds() -> [Double] {
        guard let duration = samples.last?.seconds, duration > 0 else { return [] }
        let n = max(1, Int((duration / 2).rounded()))
        // The last edge is the last sample itself, so rounding never drops it.
        func correct(at i: Int) -> Int {
            let t = i == n ? duration : duration * Double(i) / Double(n)
            return samples.last { $0.seconds <= t }?.correct ?? 0
        }
        return (0..<n).map { max(0, Double(correct(at: $0 + 1) - correct(at: $0)) / 5 / (duration / Double(n) / 60)) }
    }

    /// 1 − the speeds' standard deviation / their mean, in 0...1; nil with fewer than 2 windows or no speed.
    var consistency: Double? {
        let s = speeds()
        let mean = s.reduce(0, +) / Double(s.count)
        guard s.count > 1, mean > 0 else { return nil }
        let deviation = (s.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(s.count)).squareRoot()
        return min(1, max(0, 1 - deviation / mean))
    }

    /// Typed characters that match the target at the same position.
    var correct: Int { zip(target, typed).filter { $0 == $1 }.count }

    /// Source of the quote under the cursor; nil for unattributed quotes.
    var source: String? {
        var end = 0
        for quote in quotes {
            end += quote.text.count + 1
            if typed.count < end { return quote.source }
        }
        return quotes.last?.source
    }
}
