# Temporary: adds switches read from $LAB to the views, to see what each part costs.
p = 'src/mac/Sources/AiberTyper/TyperView.swift'
s = open(p).read()
def rep(a, b, n=1):
    global s
    assert s.count(a) >= 1, a
    s = s.replace(a, b, n)
s += '''
let lab = Set((ProcessInfo.processInfo.environment["LAB"] ?? "").split(separator: ",").map(String.init))
extension View {
    @ViewBuilder func unless<T: View>(_ off: String, _ f: (Self) -> T) -> some View { if lab.contains(off) { self } else { f(self) } }
}
'''
rep('line.blur(radius: 1.5).opacity(', 'line.unless("noblur") { $0.blur(radius: 1.5) }.opacity(')
rep('''            logo
            label("Aiber typer")''', '''            if !lab.contains("nologo") { logo } else { Color.clear.frame(width: 16, height: 16) }
            label("Aiber typer")''')
rep('''            RadialGradient(''', '''            if !lab.contains("nobg") { RadialGradient(''')
rep('''startRadius: 0, endRadius: 420)
''', '''startRadius: 0, endRadius: 420) }
''')
rep('''        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
''', '''        .unless("noclip") { $0.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
''')
rep('''            HStack(spacing: 10) {
                G.brand''', '''            if !lab.contains("nohead") { HStack(spacing: 10) {
                G.brand''')
rep('''                .accessibilityLabel("Ajustes")
            }
''', '''                .accessibilityLabel("Ajustes")
            } }
''')
rep('            RoundText(session: session)\n', '            if !lab.contains("notext") { RoundText(session: session) }\n')
rep('            RoundStats(session: session)\n', '            if !lab.contains("nostats") { RoundStats(session: session) }\n')
rep('''            HStack(spacing: 16) {
                keyHint("Tab", "idioma")
                keyHint("Shift+Tab", "colección")
                Spacer()
                roundActions
            }
''', '''            if !lab.contains("nofoot") { HStack(spacing: 16) {
                keyHint("Tab", "idioma")
                keyHint("Shift+Tab", "colección")
                Spacer()
                roundActions
            } }
''')
rep('glow: G.neon.opacity(0.8)', 'glow: lab.contains("noglow") ? nil : G.neon.opacity(0.8)')
open(p, 'w').write(s)
