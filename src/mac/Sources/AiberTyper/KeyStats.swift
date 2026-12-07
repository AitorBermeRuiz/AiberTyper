import Foundation

/// What the user gets wrong, learned from the keystrokes of every finished round: counts per key and per pair
/// of keys, and what was typed instead. For the keys and pairs a round contains, recent rounds weigh more, so it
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

    /// Keystrokes a key or a pair needs before it can count as weak.
    static let enough = 20.0
    /// Stands for the typed character when the user jumped to the letter after the expected one.
    private static let skipped = "skip"

    // The names of these three properties are the `stats.json` format: renaming one drops the saved stats.
    /// By expected key, lowercased.
    private var keys: [String: Tally] = [:]
    /// By the key before plus the expected key, both lowercased.
    private var pairs: [String: Tally] = [:]
    /// By expected key: what was typed instead, and how often.
    private var slips: [String: [String: Double]] = [:]

    /// Adds the keystrokes of one round. First it fades by 2 % the counts of the keys and pairs the round contains,
    /// once each: a keystroke counts half after 34 rounds with its key, and a key the round lacks keeps its counts.
    mutating func learn(_ strokes: [Round.Stroke]) {
        let fade = 0.98
        let faded = { (tally: Tally) in Tally(hits: tally.hits * fade, misses: tally.misses * fade) }
        let round = strokes.map { stroke in
            let key = String(stroke.expected).lowercased()
            return (stroke: stroke, key: key, pair: stroke.previous.map { String($0).lowercased() + key })
        }
        for key in Set(round.map(\.key)) {
            keys[key] = keys[key].map(faded)
            slips[key] = slips[key]?.mapValues { $0 * fade }
        }
        for pair in Set(round.compactMap(\.pair)) { pairs[pair] = pairs[pair].map(faded) }
        for (stroke, key, pair) in round {
            let hit = stroke.typed == stroke.expected
            keys[key, default: Tally()].add(hit: hit)
            if let pair { pairs[pair, default: Tally()].add(hit: hit) }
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

    /// Weighs a quote for `pickQuotes`: 1 with nothing weak in it, 31 when every character is a weak key or closes
    /// a weak pair. A typical text holds a few percent of them, so the weak ones come up about twice as often.
    func weight() -> (Quote) -> Double {
        let weakKeySet = Set(weakKeys), weakPairSet = Set(weakPairs)
        return { quote in
            let chars = Array(quote.text.lowercased()).map { String($0) }
            let count = chars.indices.filter { weakKeySet.contains(chars[$0]) || $0 > 0 && weakPairSet.contains(chars[$0 - 1] + chars[$0]) }.count
            return 1 + 30 * Double(count) / Double(max(chars.count, 1))
        }
    }

    /// Advice in Spanish for the weak keys, then for the weak pairs, worst first.
    var tips: [String] { weakKeys.compactMap(tip(key:)) + weakPairs.compactMap(tip(pair:)) }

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
    private static func isLeft(_ column: Int) -> Bool { column < columns / 2 }
    /// Which finger types `column`: one number per finger, since each index finger covers two columns (3 and 4, 5 and 6).
    private static func fingerID(_ column: Int) -> Int { column == 4 ? 3 : column == 5 ? 6 : column }
    /// The `fingerID` of each letter finger, left pinky to right pinky (thumbs type no letter).
    private static let fingerColumns = [0, 1, 2, 3, 6, 7, 8, 9]
    private static func hand(left: Bool) -> String { left ? "izquierda" : "derecha" }
    private static func finger(_ column: Int) -> String { fingers[column] + (isLeft(column) ? " izquierdo" : " derecho") }
    private static func name(_ key: String) -> String { key == " " ? "«espacio»" : "«\(key.uppercased())»" }
    private static func percent(_ tally: Tally) -> String { "\(Int((tally.rate * 100).rounded()))%" }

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
}

extension KeyStats {
    /// The stats saved at `url`; empty when the file is missing, unreadable or holds counts the app never writes.
    init(url: URL) {
        self.init()
        guard let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(KeyStats.self, from: data),
              (Array(saved.keys.values) + saved.pairs.values).allSatisfy({ $0.hits >= 0 && $0.misses >= 0 }),
              saved.slips.values.allSatisfy({ $0.values.allSatisfy { $0 >= 0 } }) else { return }
        self = saved
    }
}
