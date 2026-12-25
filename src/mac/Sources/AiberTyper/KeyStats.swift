import Foundation

/// What the user gets wrong or hesitates on, learned from the keystrokes of every finished round: counts and times
/// per key and per pair of keys, and what was typed instead. For the keys and pairs a round contains, recent rounds weigh more, so it
/// follows the user as they improve; a key the user stops typing keeps its counts.
struct KeyStats: Codable, Equatable {
    struct Tally: Codable, Equatable {
        var hits = 0.0, misses = 0.0
        var count: Double { hits + misses }
        var rate: Double { misses / count }
        mutating func add(hit: Bool) { if hit { hits += 1 } else { misses += 1 } }
        /// Lower end of the miss rate's 90 % confidence interval (Wilson): how bad the key is at least.
        var floor: Double {
            let z = 1.645, n = count, p = rate
            return (p + z * z / (2 * n) - z * (p * (1 - p) / n + z * z / (4 * n * n)).squareRoot()) / (1 + z * z / n)
        }
    }

    /// Seconds spent on the timed keystrokes of a key or a pair, as totals: never a keystroke or a time of its own.
    struct Timing: Codable, Equatable {
        var count = 0.0, sum = 0.0, squares = 0.0
        var mean: Double { sum / count }
        mutating func add(_ time: Double) { count += 1; sum += time; squares += time * time }
        /// Lower end of the mean time's 90 % confidence interval: how slow the key is at least.
        var floor: Double {
            let variance = count > 1 ? max(0, (squares - sum * sum / count) / (count - 1)) : 0
            return mean - 1.645 * (variance / count).squareRoot()
        }
    }

    /// Keystrokes a key or a pair needs before it can count as weak, and timed keystrokes before it can count as slow.
    static let enough = 20.0
    /// Stands for the typed character when the user jumped to the letter after the expected one.
    private static let skipped = "skip"

    // The names of these five properties are the `stats.json` format: renaming one drops the saved stats.
    /// By expected key, lowercased.
    private var keys: [String: Tally] = [:]
    /// By the key before plus the expected key, both lowercased.
    private var pairs: [String: Tally] = [:]
    /// By expected key: what was typed instead, and how often.
    private var slips: [String: [String: Double]] = [:]
    /// Like `keys` and `pairs`, for the keystrokes that have a time.
    private var keyTimes: [String: Timing] = [:]
    private var pairTimes: [String: Timing] = [:]

    /// Adds the keystrokes of one round. First it fades by 2 % the counts of the keys and pairs the round contains,
    /// once each: a keystroke counts half after 34 rounds with its key, and a key the round lacks keeps its counts.
    mutating func learn(_ strokes: [Round.Stroke]) {
        let fade = 0.98
        let faded = { (tally: Tally) in Tally(hits: tally.hits * fade, misses: tally.misses * fade) }
        let fadedTime = { (time: Timing) in Timing(count: time.count * fade, sum: time.sum * fade, squares: time.squares * fade) }
        let round = strokes.map { stroke in
            let key = String(stroke.expected).lowercased()
            return (stroke: stroke, key: key, pair: stroke.previous.map { String($0).lowercased() + key })
        }
        for key in Set(round.map(\.key)) {
            keys[key] = keys[key].map(faded)
            keyTimes[key] = Self.composed(key) ? nil : keyTimes[key].map(fadedTime)
            slips[key] = slips[key]?.mapValues { $0 * fade }
        }
        for pair in Set(round.compactMap(\.pair)) {
            pairs[pair] = pairs[pair].map(faded)
            pairTimes[pair] = Self.composed(String(pair.dropFirst())) ? nil : pairTimes[pair].map(fadedTime)
        }
        for (stroke, key, pair) in round {
            let hit = stroke.typed == stroke.expected
            keys[key, default: Tally()].add(hit: hit)
            if let pair { pairs[pair, default: Tally()].add(hit: hit) }
            if let time = stroke.time, !Self.composed(key), !Self.composed(String(stroke.typed).lowercased()) {
                keyTimes[key, default: Timing()].add(time)
                if let pair { pairTimes[pair, default: Timing()].add(time) }
            }
            if !hit { slips[key, default: [:]][stroke.typed == stroke.next ? Self.skipped : String(stroke.typed), default: 0] += 1 }
        }
    }

    /// Miss rate of `key`; nil until it has enough keystrokes.
    func missRate(_ key: String) -> Double? { keys[key].flatMap { $0.count >= Self.enough ? $0.rate : nil } }

    /// Keys that fail more than the user's keys do overall, worst first.
    var weakKeys: [String] {
        let bar = overall
        return weak(keys) { _ in bar }
    }

    /// Pairs whose second key fails more after the first one than it does anywhere, worst first.
    var weakPairs: [String] {
        let bar = overall
        return weak(pairs) { pair in max(bar, keys[String(pair.dropFirst())]?.rate ?? 0) }
    }

    /// Keys that take longer than the user's keys do overall, slowest first.
    var slowKeys: [String] {
        let bar = overallTime
        return slow(keyTimes) { _ in bar }
    }

    /// Pairs whose second key takes longer after the first one than it does anywhere, slowest first.
    var slowPairs: [String] {
        let bar = overallTime
        return slow(pairTimes) { pair in max(bar, keyTimes[String(pair.dropFirst())]?.mean ?? 0) }
    }

    /// How much longer than the user's overall mean `key` takes, 0.4 for 40 % more; nil until it has enough timed keystrokes.
    func slowness(_ key: String) -> Double? {
        let bar = overallTime // 0 only in a hand-edited file
        return keyTimes[key].flatMap { $0.count >= Self.enough && bar > 0 ? $0.mean / bar - 1 : nil }
    }

    /// Weighs a quote for `pickQuotes`: 1 with nothing weak or slow in it, 31 when every character is a weak or slow
    /// key or closes such a pair. A typical text holds a few percent of them, so they come up about twice as often.
    func weight() -> (Quote) -> Double {
        let practiceKeys = Set(weakKeys + slowKeys), practicePairs = Set(weakPairs + slowPairs)
        return { quote in
            let chars = Array(quote.text.lowercased()).map { String($0) }
            let count = chars.indices.filter { practiceKeys.contains(chars[$0]) || $0 > 0 && practicePairs.contains(chars[$0 - 1] + chars[$0]) }.count
            return 1 + 30 * Double(count) / Double(max(chars.count, 1))
        }
    }

    /// Advice in Spanish for the weak keys, the weak pairs, the slow keys and the slow pairs, in that order, worst first.
    var tips: [String] {
        weakKeys.compactMap(tip(key:)) + weakPairs.compactMap(tip(pair:)) + slowKeys.map(tip(slowKey:)) + slowPairs.compactMap(tip(slowPair:))
    }

    /// The line in Spanish for a key, or else a pair, that was weak in `before` and no longer is because its own miss
    /// rate went down; nil when none did. A key that leaves the list only because the overall rate rose gets nothing.
    func progress(since before: KeyStats) -> String? {
        func improved(_ table: KeyPath<KeyStats, [String: Tally]>, _ weak: [String], now: [String]) -> String? {
            weak.first { !now.contains($0) && (self[keyPath: table][$0]?.rate ?? 1) < (before[keyPath: table][$0]?.rate ?? 0) }
        }
        if let key = improved(\.keys, before.weakKeys, now: weakKeys) { return "\(Self.name(key)) ya no es una tecla débil." }
        guard let pair = improved(\.pairs, before.weakPairs, now: weakPairs) else { return nil }
        return "\(Self.name(String(pair.dropFirst()))) después de \(Self.name(String(pair.prefix(1)))) ya no es un par débil."
    }

    /// The eight fingers that type letters, left pinky to right pinky; `missRate(finger:)` takes an index into it.
    static let fingerNames = fingerColumns.map(finger)

    /// Miss rate of the letters finger `index` of `fingerNames` types; nil until they have enough keystrokes.
    func missRate(finger index: Int) -> Double? { rate { Self.fingerID($0) == Self.fingerColumns[index] } }

    /// Miss rate of the letters the left or the right hand types; nil until they have enough keystrokes.
    func missRate(left: Bool) -> Double? { rate { Self.isLeft($0) == left } }

    private var overall: Double {
        let all = Self.sum(keys.values)
        return all.count > 0 ? all.rate : 0
    }

    private var overallTime: Double {
        let all = keyTimes.values.reduce(into: Timing()) { $0.count += $1.count; $0.sum += $1.sum }
        return all.count > 0 ? all.mean : 0
    }

    private static func sum<Tallies: Sequence>(_ tallies: Tallies) -> Tally where Tallies.Element == Tally {
        tallies.reduce(into: Tally()) { $0.hits += $1.hits; $0.misses += $1.misses }
    }

    /// Miss rate of the letter keys whose column passes `column`, with the keycaps' threshold.
    private func rate(_ column: (Int) -> Bool) -> Double? {
        let total = Self.sum(keys.filter { Self.place($0.key).map { column($0.column) } ?? false }.values)
        return total.count >= Self.enough ? total.rate : nil
    }

    private func weak(_ table: [String: Tally], above bar: (String) -> Double) -> [String] {
        table.filter { $0.value.count >= Self.enough && $0.value.floor > bar($0.key) }
            .sorted { ($0.value.floor, $0.key) > ($1.value.floor, $1.key) }.map(\.key)
    }

    private func slow(_ table: [String: Timing], above bar: (String) -> Double) -> [String] {
        table.filter { $0.value.count >= Self.enough && $0.value.floor > bar($0.key) }
            .sorted { ($0.value.floor, $0.key) > ($1.value.floor, $1.key) }.map(\.key)
    }

    // MARK: Tips

    // shortcut: assumes QWERTY letter positions (the same on Spanish and US keyboards), read the layout when a Dvorak or AZERTY user asks.
    static let rows = ["qwertyuiop", "asdfghjklñ", "zxcvbnm"].map { Array($0) }
    private static let rowNames = ["superior", "central", "inferior"]
    private static let fingers = ["meñique", "anular", "corazón", "índice", "índice", "índice", "índice", "corazón", "anular", "meñique"]
    /// Letter columns of a full row: the left hand types the first half, and a key mirrors the one at `columns - 1 - column`.
    private static let columns = 10

    /// Where the letter key that types `key` sits; nil for anything that is not a letter.
    private static func place(_ key: String) -> (row: Int, column: Int)? {
        let lower = key.lowercased()
        let letter = lower == "ñ" ? lower : unaccented(lower)
        for (row, letters) in rows.enumerated() {
            if let column = letters.firstIndex(where: { String($0) == letter }) { return (row, column) }
        }
        return nil
    }

    private static func unaccented(_ key: String) -> String { key.folding(options: .diacriticInsensitive, locale: nil) }
    /// Typed with a dead key first (´ then a): the round gets one character for two key presses, so its time says nothing
    /// about the key. ñ and ç have a key of their own.
    private static func composed(_ key: String) -> Bool { !["ñ", "ç"].contains(key) && unaccented(key) != key }
    private static func isLeft(_ column: Int) -> Bool { column < columns / 2 }
    /// Which finger types `column`: one number per finger, since each index finger covers two columns (3 and 4, 5 and 6).
    private static func fingerID(_ column: Int) -> Int { column == 4 ? 3 : column == 5 ? 6 : column }
    /// The `fingerID` of each letter finger, left pinky to right pinky (thumbs type no letter).
    private static let fingerColumns = [0, 1, 2, 3, 6, 7, 8, 9]
    private static func hand(left: Bool) -> String { left ? "izquierda" : "derecha" }
    private static func finger(_ column: Int) -> String { fingers[column] + (isLeft(column) ? " izquierdo" : " derecho") }
    private static func name(_ key: String) -> String { key == " " ? "«espacio»" : "«\(key.uppercased())»" }
    private static func percent(_ tally: Tally) -> String { "\(Int((tally.rate * 100).rounded()))%" }
    private static func percentMore(_ ratio: Double) -> String { "\(Int(((ratio - 1) * 100).rounded()))%" }

    /// Why `key` fails, from what is typed instead most often, and what to do about it.
    private func tip(key: String) -> String? {
        guard let tally = keys[key], let instead = slips[key]?.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return nil }
        let head = "Fallas \(Self.name(key)) el \(Self.percent(tally)) de las veces"
        let lower = instead.lowercased()
        if instead == Self.skipped {
            return head + ": te la saltas y escribes la letra siguiente. Tus dedos van por delante; baja el ritmo en esa letra."
        }
        // Keys are lowercased, so a slip equal to the key is a capital that came out lowercase; the other case is the reverse.
        if instead == key { return head + " por la mayúscula. Mantén Shift con el meñique de la otra mano hasta soltar la letra." }
        if lower == key { return head + " por una mayúscula de más. Suelta Shift antes de pulsar la letra." }
        if ![key, lower].contains("ñ"), Self.unaccented(lower) == Self.unaccented(key) {
            if Self.unaccented(key) == key { return head + " por un acento de más. Mira si la palabra lo lleva antes de pulsar el acento." }
            return head + " por el acento. Pulsa primero el acento y después la vocal, sin correr entre las dos."
        }
        guard let at = Self.place(key), let other = Self.place(instead) else {
            return head + ": sueles escribir \(Self.name(instead)). Practícala despacio hasta que salga sola."
        }
        let typed = head + ": escribes \(Self.name(instead))"
        if at.row == other.row, abs(at.column - other.column) == 1 {
            if Self.fingerID(at.column) == Self.fingerID(other.column) {
                return typed + ", la tecla de al lado. Las dos van con el \(Self.finger(at.column)): estira solo el dedo hasta \(Self.name(key)) y devuélvelo a su sitio."
            }
            return typed + ", la tecla de al lado. La mano \(Self.hand(left: Self.isLeft(at.column))) se te va hacia la \(Self.hand(left: other.column < at.column)); recoloca los índices en F y J."
        }
        if at.column == other.column {
            return typed + ", el mismo dedo en otra fila. Mueve solo el \(Self.finger(at.column)) hasta la fila \(Self.rowNames[at.row]), sin desplazar la mano."
        }
        if at.row == other.row, at.column + other.column == Self.columns - 1 {
            return typed + ", la misma posición en la otra mano. \(Self.name(key)) va con el \(Self.finger(at.column))."
        }
        return head + ": sueles escribir \(Self.name(instead)). \(Self.name(key)) va con el \(Self.finger(at.column)); practícala despacio hasta que salga sola."
    }

    /// Why the second key of `pair` fails right after the first one. Only for two letters: the cause is in the fingers.
    private func tip(pair: String) -> String? {
        let first = String(pair.prefix(1)), key = String(pair.dropFirst())
        guard let tally = pairs[pair], let a = Self.place(first), let b = Self.place(key) else { return nil }
        let head = "Fallas \(Self.name(key)) sobre todo después de \(Self.name(first)) (el \(Self.percent(tally)) de las veces). "
        if first == key { return head + "Es una letra doble: pulsa dos veces con calma, sin rebotar el dedo." }
        if Self.fingerID(a.column) == Self.fingerID(b.column) {
            return head + "Las dos van con el \(Self.finger(b.column)): ese salto es lento, baja el ritmo ahí."
        }
        if Self.isLeft(a.column) == Self.isLeft(b.column) {
            return head + "Las dos van con la mano \(Self.hand(left: Self.isLeft(b.column))): al pulsar \(Self.name(first)) la mano se mueve y pierde su sitio. Vuelve a la fila central antes de \(Self.name(key))."
        }
        return head + "Van con manos distintas: no cambies de mano con prisa y mantén los índices en F y J."
    }

    /// Why `key` takes longer, from where it sits. Anything that is not a letter gets the head alone.
    private func tip(slowKey key: String) -> String {
        let head = "Dudas en \(Self.name(key)): tardas un \(Self.percentMore((keyTimes[key]?.mean ?? 0) / overallTime)) más que en el resto."
        guard let at = Self.place(key) else { return head }
        if at.column == 4 || at.column == 5 {
            return head + " Es un estiramiento del \(Self.finger(at.column)): alarga el dedo sin mover la mano y vuelve a la \(Self.isLeft(at.column) ? "F" : "J")."
        }
        if at.row != 1 {
            return head + " Está en la fila \(Self.rowNames[at.row]): mueve solo el \(Self.finger(at.column)) y vuelve a la fila central."
        }
        return head + " Va con el \(Self.finger(at.column)); practícala despacio hasta que salga sola."
    }

    /// Why the second key of `pair` takes longer right after the first one. Only for two letters, like weak pairs.
    private func tip(slowPair pair: String) -> String? {
        let first = String(pair.prefix(1)), key = String(pair.dropFirst())
        guard let time = pairTimes[pair], let keyTime = keyTimes[key], keyTime.sum > 0, let a = Self.place(first), let b = Self.place(key) else { return nil }
        let head = "Dudas en \(Self.name(key)) después de \(Self.name(first)): tardas un \(Self.percentMore(time.mean / keyTime.mean)) más que en otras \(Self.name(key)). "
        if first == key { return head + "Es una letra doble: pulsa dos veces seguidas sin levantar la mano." }
        if Self.fingerID(a.column) == Self.fingerID(b.column) {
            return head + "Las dos van con el \(Self.finger(b.column)): mueve el dedo directo de una a otra, sin volver a la fila central."
        }
        if Self.isLeft(a.column) == Self.isLeft(b.column) {
            let hand = Self.hand(left: Self.isLeft(b.column))
            if a.row != b.row { return head + "Cambias de fila con la mano \(hand): deja la muñeca quieta y mueve solo los dedos." }
            return head + "Las dos van con la mano \(hand): encadénalas como un solo gesto."
        }
        return head + "Van con manos distintas: prepara la segunda mano mientras pulsas la primera."
    }
}

extension KeyStats {
    /// Reads a `stats.json` from before the timings too: their tables are the only optional ones.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keys = try container.decode([String: Tally].self, forKey: .keys)
        pairs = try container.decode([String: Tally].self, forKey: .pairs)
        slips = try container.decode([String: [String: Double]].self, forKey: .slips)
        keyTimes = try container.decodeIfPresent([String: Timing].self, forKey: .keyTimes) ?? [:]
        pairTimes = try container.decodeIfPresent([String: Timing].self, forKey: .pairTimes) ?? [:]
    }

    /// The stats saved at `url`; empty when there are none to use.
    init(url: URL) { self = Self.read(url) ?? KeyStats() }

    /// The stats saved at `url`: empty when the file is missing, malformed or holds counts the app never writes, nil when
    /// it is there but cannot be read now (locked by a backup, say), so nobody saves over it.
    static func read(_ url: URL) -> KeyStats? {
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            return (error as? CocoaError)?.code == .fileReadNoSuchFile ? KeyStats() : nil
        }
        guard let saved = try? JSONDecoder().decode(KeyStats.self, from: data),
              (Array(saved.keys.values) + saved.pairs.values).allSatisfy({ $0.hits >= 0 && $0.misses >= 0 }),
              saved.slips.values.allSatisfy({ $0.values.allSatisfy { $0 >= 0 } }),
              (Array(saved.keyTimes.values) + saved.pairTimes.values).allSatisfy({ $0.count >= 0 && $0.sum >= 0 && $0.squares >= 0 }) else { return KeyStats() }
        return saved
    }
}
