# Temporary: a fixed text, commands to put the card in a given state and to photograph it. patch.py <src/mac dir>
import sys
d = sys.argv[1] + '/Sources/AiberTyper/'
def edit(name, pairs):
    s = open(d + name).read()
    for a, b in pairs:
        assert s.count(a) == 1, (name, s.count(a), a)
        s = s.replace(a, b)
    open(d + name, 'w').write(s)
edit('Session.swift', [('''maxChars: charsFor(wpm: wpm, seconds: 90), weight: stats.weight()))
''', '''maxChars: charsFor(wpm: wpm, seconds: 90), weight: stats.weight()))
        if ProcessInfo.processInfo.environment["LABTEXT"] != nil {
            round = Round(quotes: [Quote(text: "La vida es muy corta y ansiosa para quienes olvidan el pasado, descuidan el presente y temen el futuro. ¿Qué más da?", source: "Séneca"),
                                   Quote(text: "Árbol, Ñandú y pingüino: no hay viento favorable para quien no sabe a qué puerto se dirige en la noche.", source: nil)])
        }
''')])
edit('main.swift', [('''        default: print("unknown")
''', '''        case "put": // types n characters, one mistake left in, 0.25 s apart, the first one 60 s ago
            let n = Int(command[1])!, goal = Array(session.round.target), start = Date().addingTimeInterval(-60)
            for i in 1...min(n, goal.count) {
                var t = Array(goal[..<i])
                if i > 5, command.count > 2 { t[4] = "x"; t[5] = "x" }
                session.type(String(t), now: start.addingTimeInterval(Double(i) * 0.25 + (i % 17 == 0 ? 0.12 : 0)))
            }
            print("put")
        case "new": session.newRound(); print("new")
        case "window": print("window \\(panel?.windowNumber ?? 0) \\(panel?.frame ?? .zero) scale \\(panel?.backingScaleFactor ?? 0)")
        case "dark": print("dark")
        default: print("unknown")
'''), ('''    func hide() {
        panel?.orderOut(nil) // windowDidChangeOcclusionState ends the welcome
''', '''    func hide() {
        panel?.orderOut(nil) // windowDidChangeOcclusionState ends the welcome
        if ProcessInfo.processInfo.environment["LABDROP"] != nil {
            input.removeFromSuperview()
            panel?.contentViewController = nil
            panel = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { malloc_zone_pressure_relief(nil, 0) }
        }
''')])
if len(sys.argv) > 2:  # switches for the look of the text
    edit('RoundLayers.swift', [
        ('static func baseline(_ font: NSFont) -> CGFloat { font.ascender.rounded() }', '''static let lab = ProcessInfo.processInfo.environment["LABINK"] ?? ""
    static func baseline(_ font: NSFont) -> CGFloat { lab.contains("h") ? (font.ascender * 2).rounded() / 2 : lab.contains("r") ? font.ascender : font.ascender.rounded() }'''),
        ('let scale = max(1, abs(context.userSpaceToDeviceSpaceTransform.a))', '''let scale = lab.contains("p") ? 1 : max(1, abs(context.userSpaceToDeviceSpaceTransform.a))
        FileHandle.standardError.write(Data("LAB ctm \\(context.ctm.a) \\(context.userSpaceToDeviceSpaceTransform.a) asc \\(typed.ascender) desc \\(typed.descender)\\n".utf8))''')])
