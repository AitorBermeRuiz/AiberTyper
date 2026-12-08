import AppKit
import SwiftUI

/// Aiber Bermejo palette and brand mark (see design/brand/README.md).
enum G {
    static let bg = Color(0x1B1113), fg = Color(0xF6EEF0), pink = Color(0xF497A9), neon = Color(0xE83A59)
    static let yellow = Color(0xF5D547)

    static func muted(_ contrast: ColorSchemeContrast) -> Color { contrast == .increased ? Color(0xD9CCD0) : Color(0xAA989C) }
    static func border(_ contrast: ColorSchemeContrast) -> Color { contrast == .increased ? Color(0x7C5E66) : Color(0x3C262B) }

    static let textSize: CGFloat = 23
    /// We wrap the text ourselves (to show only a few lines), so count how many monospaced characters fit
    /// the 584 pt text column (640 card minus 28 padding per side).
    static let charsPerLine = max(10, Int((584 - 2) / advance))
    /// Width of one SF Mono character of the typed text; the caret is placed with it.
    static let advance = ("M" as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: textSize, weight: .regular)]).width

    /// SF Mono: typed text, header signature, numbers.
    static func mono(_ size: CGFloat) -> Font { .system(size: size, design: .monospaced) }

    /// Plum background with the soft pink glow from the top-left corner.
    static var background: some View {
        ZStack {
            bg
            RadialGradient(colors: [pink.opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 420)
        }
    }

    static func label(_ s: String) -> some View {
        Text(s.uppercased()).font(mono(12)).tracking(2).foregroundStyle(pink)
    }

    /// Official Aiber Logo 1B (chevron A with shortened right leg + base cursor bar) and product header.
    static var brand: some View {
        HStack(spacing: 8) {
            logo
            label("Aiber typer")
        }
    }

    static var logo: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, s = min(w, h)
            let stroke = s * 0.135
            var chevron = Path()
            chevron.move(to: CGPoint(x: w * 0.18, y: h * 0.77))
            chevron.addLine(to: CGPoint(x: w * 0.48, y: h * 0.21))
            chevron.addLine(to: CGPoint(x: w * 0.65, y: h * 0.53))
            ctx.stroke(chevron, with: .color(pink), style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round))
            let barY = h * 0.77 + stroke * 0.5 - stroke
            let cursor = CGRect(x: w * 0.56, y: barY, width: w * 0.30, height: stroke)
            ctx.fill(Path(roundedRect: cursor, cornerRadius: stroke * 0.48), with: .color(neon))
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}

/// One bar per round, oldest first; the selected one (the latest round by default) is highlighted.
/// With `onSelect`, each bar lights up on hover and a click selects it.
struct WPMBars: View {
    let wpms: [Double]
    var height: CGFloat = 48
    var selected: Int? = nil
    var onSelect: ((Int) -> Void)? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(wpms.indices, id: \.self) { i in
                if let onSelect {
                    HoverButton(action: { onSelect(i) }) { hovered in
                        bar(i, hovered: hovered)
                            .frame(maxWidth: 22, maxHeight: .infinity, alignment: .bottom)
                            .contentShape(Rectangle()) // the whole column is clickable, not only the bar
                    }
                    .accessibilityLabel("Ronda \(i + 1): \(Int(wpms[i].rounded())) palabras por minuto")
                    .accessibilityAddTraits(i == highlighted ? .isSelected : [])
                } else {
                    bar(i, hovered: false)
                }
            }
        }
        .frame(height: height, alignment: .bottom)
    }

    private var highlighted: Int { selected ?? wpms.count - 1 }

    private func bar(_ i: Int, hovered: Bool) -> some View {
        let top = wpms.max() ?? 0, low = (wpms.min() ?? 0) * 0.7
        return RoundedRectangle(cornerRadius: 3)
            .fill(i == highlighted ? AnyShapeStyle(LinearGradient(colors: [G.pink, G.neon], startPoint: .top, endPoint: .bottom))
                  : AnyShapeStyle(G.pink.opacity(hovered ? 0.65 : 0.3)))
            .frame(maxWidth: 22)
            .frame(height: top > low ? 6 + (height - 6) * (wpms[i] - low) / (top - low) : height)
    }
}

extension Color {
    init(_ hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Plain button that reports hover (for a light highlight) and shows a pointing-hand cursor.
struct HoverButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: (_ hovered: Bool) -> Label
    @StateObject private var hover = HoverState()

    var body: some View {
        // A click can hide or replace this view without a mouse-exit event, so clear the hover first.
        Button { hover.on = false; NSCursor.arrow.set(); action() } label: { label(hover.on) }
            .buttonStyle(.plain)
            .onHover { inside in
                hover.on = inside
                // set(), not push/pop: a view removed while hovered never pops, and pushes would pile up.
                (inside ? NSCursor.pointingHand : NSCursor.arrow).set()
            }
            .animation(.easeOut(duration: 0.15), value: hover.on)
            // Removed or backgrounded while hovered: no mouse-exit arrives, so reset here.
            .onDisappear { hover.on = false; NSCursor.arrow.set() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in hover.on = false }
    }
}

/// Observable hover flag. `@StateObject` works without the SwiftUI macro plugin missing from this toolchain.
final class HoverState: ObservableObject {
    @Published var on = false
}

/// Content that animates once when it appears: `played` is false on its first frame and true from then on.
/// With `settled`, it shows the end at once: the README renders, which never run `onAppear`.
struct PlayOnAppear<Content: View>: View {
    @ViewBuilder let content: (_ played: Bool) -> Content
    @StateObject private var played = HoverState()
    @Environment(\.settled) private var settled

    var body: some View { content(played.on || settled).onAppear { played.on = true } }
}

/// A whole number that counts through the values between two states when animated.
struct CountUp: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text("\(Int(value.rounded()))") }
}

/// One burst of particles in the brand colors: `t` goes from 0 to 1 once, and nothing is drawn outside that run.
struct Burst: View, Animatable {
    var t: Double
    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            guard t > 0, t < 1 else { return }
            let colors = [G.pink, G.neon, G.yellow]
            for i in 0..<36 {
                // Fixed pseudo-random angle and speed per particle, so every burst looks the same.
                let angle = Double(i) / 36 * 2 * .pi + sin(Double(i) * 12.9898) * 0.3
                let distance = (60 + 50 * abs(sin(Double(i) * 78.233))) * t
                let r = 2 + Double(i % 3)
                let x = size.width / 2 + cos(angle) * distance, y = size.height / 2 + sin(angle) * distance + 30 * t * t
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color(colors[i % 3].opacity(1 - t)))
            }
        }
        .frame(width: 320, height: 220)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct TyperView: View {
    let session: Session
    var onImport: () -> Void
    var onClose: () -> Void
    var onSettings: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var muted: Color { G.muted(contrast) }
    private var border: Color { G.border(contrast) }

    var body: some View {
        Group {
            if session.picking {
                picker
            } else if let r = session.result {
                results(r)
            } else {
                typing
            }
        }
        .frame(width: 640)
        .background(G.background.accessibilityHidden(true))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(border, lineWidth: 1))
    }

    private var typing: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                G.brand
                Spacer()
                pills([session.collection.name + " ▾"], selected: session.collection.name + " ▾", spoken: "Colección") {
                    session.openPicker()
                }
                pills([Lang.es.label, Lang.en.label], selected: session.lang.label, spoken: "Idioma") {
                    session.toggleLanguage()
                }
                HoverButton(action: onSettings) { hovered in
                    Image(systemName: "gearshape").font(.system(size: 14, weight: .medium))
                        .foregroundStyle(hovered ? G.pink : muted)
                        .contentShape(Rectangle())
                }
                .focusable(false)
                .help("Ajustes (⌘,)")
                .accessibilityLabel("Ajustes")
            }
            if session.welcome {
                Text(session.welcomeText)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Views of their own: a keystroke redraws them, not the whole card.
            RoundText(session: session)
            RoundSource(session: session)
            RoundStats(session: session)
            HStack(spacing: 16) {
                keyHint("Tab", "idioma")
                keyHint("Shift+Tab", "colección")
                Spacer()
                roundActions
            }
        }
        .padding(28)
    }

    /// Mouse equivalents of Enter and Esc; each button shows its key.
    private var roundActions: some View {
        HStack(spacing: 10) {
            actionButton("Otra ronda", key: "Enter", primary: true) { session.newRound() }
            actionButton("Cerrar", key: "Esc", primary: false, action: onClose)
        }
    }

    private func actionButton(_ title: String, key: String, primary: Bool, action: @escaping () -> Void) -> some View {
        HoverButton(action: action) { hovered in
            HStack(spacing: 8) {
                Text(title).font(.system(size: 12, weight: .semibold, design: .rounded))
                keycap(key, color: primary ? G.bg : hovered ? G.pink : muted)
            }
            .foregroundStyle(primary ? G.bg : hovered ? G.pink : muted)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(primary ? (hovered ? G.neon : G.pink) : .clear))
            .overlay(Capsule().strokeBorder(primary ? .clear : hovered ? G.pink : muted.opacity(0.6), lineWidth: 1))
            .contentShape(Capsule())
        }
    }

    /// A key name in a small keycap followed by what it does.
    private func keyHint(_ key: String, _ action: String) -> some View {
        HStack(spacing: 6) {
            keycap(key, color: muted)
            Text(action).font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(key): \(action)")
    }

    private func keycap(_ key: String, color: Color) -> some View {
        Text(key)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.7), lineWidth: 1))
    }

    /// Filterable list of collections; the keys are mapped by PanelKey in Keys.swift.
    private var picker: some View {
        VStack(alignment: .leading, spacing: 16) {
            G.label("Colección")
            Text(session.filter.isEmpty ? "escribe para filtrar" : session.filter)
                .font(G.mono(16))
                .foregroundStyle(session.filter.isEmpty ? muted : G.pink)
                .accessibilityLabel("Filtro: \(session.filter)")
            VStack(alignment: .leading, spacing: 4) {
                if session.matches.isEmpty {
                    Text("Sin resultados").font(.system(size: 14, design: .rounded)).foregroundStyle(muted)
                }
                ForEach(Array(session.matches.enumerated()), id: \.element.id) { i, collection in
                    let selected = i == session.selection
                    HoverButton(action: { session.chooseMatch(at: i) }) { hovered in
                        HStack {
                            if session.favorites.contains(collection.id) { Text("★").accessibilityLabel("favorita") }
                            Text(collection.name).font(.system(size: 15, weight: selected ? .bold : .regular, design: .rounded))
                            Spacer()
                            if collection.id == session.collection.id { Text("✓").foregroundStyle(G.neon).accessibilityLabel("actual") }
                        }
                        .foregroundStyle(selected ? G.bg : .primary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? G.pink : hovered ? G.pink.opacity(0.15) : .clear))
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            ForEach(session.problems, id: \.self) { Text($0).font(.system(size: 12, design: .rounded)).foregroundStyle(G.neon) }
            HoverButton(action: onImport) { hovered in
                Text("＋ Importar colección…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(hovered ? G.neon : G.pink)
            }
            .focusable(false)
            HStack(spacing: 12) {
                keyHint("Ctrl+J/K", "mover")
                keyHint("Ctrl+F", "favorita")
                keyHint("Ctrl+I", "importar")
                keyHint("Enter", "elegir")
                keyHint("Esc", "volver")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(28)
    }

    private func pills(_ labels: [String], selected: String, spoken: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            ForEach(labels, id: \.self) { label in
                let isSelected = label == selected
                // Each option is its own target, so hovering one never restyles the others.
                // Clicking the already selected option of a group does nothing.
                HoverButton(action: { if !isSelected || labels.count == 1 { action() } }) { hovered in
                    Text(label)
                        .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? G.bg : hovered ? G.fg : muted)
                        .padding(.horizontal, isSelected ? 10 : 0).padding(.vertical, isSelected ? 3 : 0)
                        .background(Capsule().fill(isSelected ? (hovered ? G.neon : G.pink) : .clear))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spoken): \(selected)")
        .accessibilityAction { action() }
        .accessibilityAddTraits(.isButton)
    }

    private func results(_ r: RoundResult) -> some View {
        let wpm = Int(r.wpm.rounded())
        let accuracy = Int((r.accuracy * 100).rounded())
        let seconds = Int(r.seconds.rounded())
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 0) {
                // The WPM counts up and a record pops in once; with Reduce Motion everything shows at once.
                PlayOnAppear { played in
                    VStack(alignment: .leading, spacing: 6) {
                        G.label("Palabras por minuto")
                        CountUp(value: played || reduceMotion ? r.wpm : 0)
                            .font(.system(size: 104, weight: .heavy, design: .rounded)).tracking(-3)
                            .foregroundStyle(LinearGradient(colors: [G.fg, G.pink], startPoint: .top, endPoint: .bottom))
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: played)
                            .background {
                                if session.isRecord && !reduceMotion {
                                    Burst(t: played ? 1 : 0).animation(.easeOut(duration: 1.2), value: played)
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(wpm) palabras por minuto")
                        HStack(spacing: 8) {
                            if session.isRecord {
                                Text("NUEVO RÉCORD").font(G.mono(11).bold()).foregroundStyle(G.yellow)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(G.yellow.opacity(0.7)))
                                    .scaleEffect(played || reduceMotion ? 1 : 0.3)
                                    .opacity(played || reduceMotion ? 1 : 0)
                                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.55).delay(0.4), value: played)
                                    .accessibilityLabel("Nuevo récord")
                            }
                            if let avg = session.averageBefore {
                                let delta = Int((r.wpm - avg).rounded())
                                Text("\(delta >= 0 ? "+" : "−")\(abs(delta)) sobre tu media").font(.system(size: 13, design: .rounded)).foregroundStyle(muted)
                            }
                        }
                        if !session.newAchievements.isEmpty { achievementTag }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Rectangle().fill(border).frame(width: 1).padding(.vertical, 6).accessibilityHidden(true)
                Grid(alignment: .leading, horizontalSpacing: 40, verticalSpacing: 22) {
                    GridRow {
                        StatCell("\(accuracy)%", "precisión", spoken: "\(accuracy) por ciento de precisión")
                        StatCell("\(seconds)s", "tiempo", spoken: "\(seconds) segundos")
                    }
                    GridRow {
                        StatCell("\(session.round.correct)", "correctas", spoken: "\(session.round.correct) correctas")
                        StatCell("\(session.round.errors)", "errores", G.neon, spoken: "\(session.round.errors) errores")
                    }
                }
                .padding(.leading, 36)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // History and this round's curve share one row; either takes it alone when the other has nothing to show.
            let history = Array(session.recentWPMs.suffix(15)), speeds = session.round.speeds()
            if history.count > 1 || speeds.count > 1 {
                HStack(alignment: .top, spacing: 28) {
                    if history.count > 1 { historyChart(history, beside: speeds.count > 1).frame(maxWidth: .infinity, alignment: .leading) }
                    if speeds.count > 1 { roundCurve(speeds, seconds: r.seconds).frame(maxWidth: .infinity) }
                }
                .padding(.top, 14)
                .overlay(alignment: .top) { Rectangle().fill(border).frame(height: 1).accessibilityHidden(true) }
            }
            if let (heading, tip) = session.progress.map({ ("Progreso", $0) }) ?? session.stats.tips.first.map({ ("Consejo", $0) }) {
                VStack(alignment: .leading, spacing: 6) {
                    G.label(heading)
                    Text(tip).font(.system(size: 13, design: .rounded)).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !session.note.isEmpty {
                Text(session.note).font(.system(size: 12, design: .rounded)).foregroundStyle(G.neon)
            }
            HStack {
                streakAndGoal
                Spacer()
                roundActions
            }
        }
        .padding(30)
    }

    /// The achievements the finished round earned, in the style of the record tag. It gets its own line under it and
    /// wraps inside its border: the longest first round fills two lines of the column, which must not clip them.
    private var achievementTag: some View {
        let names = session.newAchievements.map(\.name)
        // A non-breaking space keeps a name whole and glues the label to the first one, so the tag breaks only after a
        // comma, never inside a name (the worst first round broke "50" from "ppm" without it).
        let shown = "LOGRO:\u{00A0}" + names.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: ", ")
        return Text(shown)
            .font(G.mono(11).bold())
            .foregroundStyle(G.yellow)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(G.yellow.opacity(0.7)))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("\(names.count == 1 ? "Logro" : "Logros"): " + names.joined(separator: ", "))
    }

    /// Days in a row (from 2 on) and today's rounds against the daily goal, left of the round buttons.
    private var streakAndGoal: some View {
        let streak = session.streak(), today = session.roundsToday()
        let streakText = streak >= 2 ? "Racha: \(streak) días" : nil
        let goalText = today >= dailyGoal ? "Objetivo de hoy cumplido" : "Hoy: \(today) de \(dailyGoal)"
        return HStack(spacing: 12) {
            if let streakText {
                Text(streakText).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(G.pink)
                Text("·").font(.system(size: 13, design: .rounded)).foregroundStyle(muted)
            }
            if today >= dailyGoal {
                Text("✓ " + goalText).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(G.pink)
            } else {
                HStack(spacing: 6) {
                    Text(goalText).font(.system(size: 13, design: .rounded)).foregroundStyle(muted)
                    HStack(spacing: 4) {
                        ForEach(0..<dailyGoal, id: \.self) { i in
                            Circle().strokeBorder(G.pink, lineWidth: 1).background(Circle().fill(i < today ? G.pink : .clear))
                                .frame(width: 7, height: 7)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([streakText, goalText].compactMap { $0 }.joined(separator: ", "))
    }

    /// Bars for recent rounds; the last one (this round) is highlighted. Beside the round's curve each column takes half the
    /// row and the bars narrow to fit it.
    private func historyChart(_ wpms: [Double], beside: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                G.label("Historial")
                Spacer()
                Text(beside ? "\(wpms.count) rondas" : "últimas \(wpms.count) rondas").font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
            }
            WPMBars(wpms: wpms)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Historial de las últimas \(wpms.count) rondas: " + wpms.map { "\(Int($0.rounded()))" }.joined(separator: ", ") + " palabras por minuto")
    }

    /// This round's speed per window (`Round.speeds`) with its mean, the slowest window and the consistency.
    private func roundCurve(_ speeds: [Double], seconds: Double) -> some View {
        let lo = speeds.min() ?? 0, hi = speeds.max() ?? 0, dip = speeds.firstIndex(of: lo) ?? 0
        let mean = speeds.reduce(0, +) / Double(speeds.count)
        // Points span the round, so a point's second is its share of the round's time.
        let dipSeconds = Int((Double(dip) / Double(speeds.count - 1) * seconds).rounded())
        let consistency = session.round.consistency.map { Int(($0 * 100).rounded()) }
        let muted = muted
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                G.label("Esta ronda").fixedSize()
                Spacer()
                if let consistency {
                    (Text("Regularidad: ").foregroundStyle(muted) + Text("\(consistency)%").fontWeight(.semibold).foregroundStyle(G.fg))
                        .font(.system(size: 12, design: .rounded))
                }
            }
            Canvas { ctx, size in
                // The bottom 16 pt hold the labels; the plot spans the slowest to the fastest window.
                let w = size.width, plot = size.height - 16
                let x = { (i: Int) in CGFloat(i) / CGFloat(speeds.count - 1) * w }
                let y = { (v: Double) in 2 + (hi > lo ? 1 - (v - lo) / (hi - lo) : 0.5) * (plot - 2) }
                var line = Path()
                line.addLines(speeds.indices.map { CGPoint(x: x($0), y: y(speeds[$0])) })
                var area = line
                area.addLine(to: CGPoint(x: w, y: plot))
                area.addLine(to: CGPoint(x: 0, y: plot))
                area.closeSubpath()
                ctx.fill(area, with: .linearGradient(Gradient(colors: [G.pink.opacity(0.32), G.pink.opacity(0)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: plot)))
                ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y(mean))); $0.addLine(to: CGPoint(x: w, y: y(mean))) },
                           with: .color(Color(0x7C5E66)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                ctx.stroke(line, with: .color(G.pink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                let dot = CGPoint(x: x(dip), y: y(lo))
                ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)), with: .color(G.neon))
                let font = G.mono(10).weight(.medium)
                let dipLabel = ctx.resolve(Text("\(dipSeconds) s · \(Int(lo.rounded())) ppm").font(font).foregroundStyle(G.neon))
                let first = ctx.resolve(Text("0 s").font(font).foregroundStyle(muted))
                let last = ctx.resolve(Text("\(Int(seconds.rounded())) s").font(font).foregroundStyle(muted))
                // The dip label stays inside the chart and hides an end label it would cover.
                let half = dipLabel.measure(in: size).width / 2, dipX = min(max(dot.x, half), w - half)
                ctx.draw(dipLabel, at: CGPoint(x: dipX, y: size.height), anchor: .bottom)
                if dipX - half > first.measure(in: size).width + 6 { ctx.draw(first, at: CGPoint(x: 0, y: size.height), anchor: .bottomLeading) }
                if dipX + half < w - last.measure(in: size).width - 6 { ctx.draw(last, at: CGPoint(x: w, y: size.height), anchor: .bottomTrailing) }
            }
            .frame(height: 62)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Velocidad de la ronda")
        .accessibilityValue("entre \(Int(lo.rounded())) y \(Int(hi.rounded())) palabras por minuto, con un bajón a los \(dipSeconds) segundos"
                            + (consistency.map { ". Regularidad: \($0) por ciento" } ?? ""))
    }
}

/// A value over its caption: the live stats and the results grid.
private struct StatCell: View {
    let value: String, caption: String, color: Color, size: CGFloat, spoken: String
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ value: String, _ caption: String, _ color: Color = G.pink, size: CGFloat = 30, spoken: String) {
        (self.value, self.caption, self.color, self.size, self.spoken) = (value, caption, color, size, spoken)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(G.mono(size).bold()).foregroundStyle(color)
            Text(caption).font(.system(size: 12, design: .rounded)).foregroundStyle(G.muted(contrast))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The round's text around the cursor: three sharp lines, the line before and after blurred, the rest hidden.
private struct RoundText: View {
    let session: Session
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let target = Array(session.round.target), typed = Array(session.round.typed)
        let lines = wrapLines(session.round.target, width: G.charsPerLine)
        let window = lineWindow(lines, cursor: typed.count)
        let smooth = session.smoothCaret
        let line = { (i: Int, dimmed: Bool) in
            TextLine(runs: markRuns(target, typed: typed, in: lines[i]).map { TextLine.Run(text: String(target[$0.range]), mark: $0.mark) },
                     caret: smooth && !dimmed && lines[i].contains(typed.count) ? typed.count - lines[i].lowerBound : nil,
                     blockCursor: !smooth, dimmed: dimmed, contrast: contrast, reduceMotion: reduceMotion)
                .equatable()
        }
        VStack(alignment: .leading, spacing: 8) {
            if let before = window.before { line(before, true) }
            ForEach(window.focus, id: \.self) { line($0, false) }
            if let after = window.after { line(after, true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One line of the round. Equatable, with everything it draws from in its properties, so a keystroke redraws the line
/// it changes and skips the others.
private struct TextLine: View, Equatable {
    struct Run: Equatable { var text: String; var mark: Mark }
    /// The line as runs of characters drawn alike: one styled string per run, since one per character cost most of a keystroke.
    let runs: [Run]
    /// Column of the sliding caret while it is on this line.
    let caret: Int?
    /// The cursor character carries its own pink block: the sliding caret is off.
    let blockCursor: Bool
    let dimmed: Bool
    let contrast: ColorSchemeContrast
    let reduceMotion: Bool

    var body: some View {
        let line = Text(styled).font(G.mono(G.textSize)).lineLimit(1).fixedSize()
        if dimmed {
            line.blur(radius: 1.5).opacity(contrast == .increased ? 0.7 : 0.45).accessibilityHidden(true)
        } else {
            line.background {
                // The caret behind the current character, placed with the monospaced advance; it slides along its line (S11),
                // and an 80 ms slide retargeted on each keystroke is never behind the typing (S12). One caret per line:
                // moving to another line (or scrolling the window) shows a new one, so it jumps.
                if let caret {
                    Bar(x: CGFloat(caret) * G.advance, width: G.advance, radius: 3, colors: [G.pink], slide: reduceMotion ? nil : .easeOut(0.08))
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var styled: AttributedString {
        var out = AttributedString()
        for run in runs {
            var a = AttributedString(run.text)
            switch run.mark {
            case .correct: a.foregroundColor = G.fg
            case .wrong:
                a.foregroundColor = G.neon
                a.backgroundColor = G.neon.opacity(0.2)
            case .cursor:
                a.foregroundColor = G.bg
                if blockCursor { a.backgroundColor = G.pink }
            case .pending: a.foregroundColor = G.muted(contrast).opacity(contrast == .increased ? 0.8 : 0.5)
            }
            out += a
        }
        return out
    }
}

/// The source of the quote under the cursor.
private struct RoundSource: View {
    let session: Session
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if let source = session.round.source {
            Text("— \(source)").font(.system(size: 12, design: .rounded)).foregroundStyle(G.muted(contrast))
        }
    }
}

/// Live WPM and accuracy over the progress bar.
private struct RoundStats: View {
    let session: Session
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Redraw twice a second so WPM and the ghost keep moving while you pause; idle when hidden or not started.
        if session.visible, session.round.live() != nil {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                VStack(alignment: .leading, spacing: 20) {
                    liveStats(session.round.live(now: context.date))
                    progressBar(now: context.date)
                }
            }
        } else {
            liveStats(session.round.live())
            progressBar(now: nil)
        }
    }

    private func liveStats(_ stats: (wpm: Double, accuracy: Double)?) -> some View {
        HStack(alignment: .bottom, spacing: 28) {
            StatCell(stats.map { "\(Int($0.wpm.rounded()))" } ?? "—", "ppm", size: 28,
                     spoken: stats.map { "\(Int($0.wpm.rounded())) palabras por minuto" } ?? "Palabras por minuto: sin datos")
            StatCell(stats.map { "\(Int(($0.accuracy * 100).rounded()))%" } ?? "—", "precisión", size: 28,
                     spoken: stats.map { "\(Int(($0.accuracy * 100).rounded())) por ciento de precisión" } ?? "Precisión: sin datos")
        }
    }

    /// The typed fraction and, from the first keystroke on (`now` is the tick), the ghost at the recent pace.
    private func progressBar(now: Date?) -> some View {
        let progress = session.round.target.isEmpty ? 0 : Double(session.round.typed.count) / Double(session.round.target.count)
        let ghost = now.flatMap { session.ghost(now: $0) }
        // Placed where it will be at the next tick and moved there linearly, so it is exact at every instant.
        let shown = now.flatMap { session.ghost(now: reduceMotion ? $0 : $0.addingTimeInterval(0.5)) }
        let side = ghost.map { progress >= $0 ? ", por delante de tu marca" : ", por detrás de tu marca" } ?? ""
        return GeometryReader { g in
            ZStack {
                Capsule().fill(G.border(contrast))
                // Radius 2 is half the bar: a capsule.
                Bar(x: 0, width: g.size.width * progress, radius: 2, colors: [G.pink, G.neon], glow: G.neon.opacity(0.8),
                    slide: reduceMotion ? nil : .easeOut(0.08))
            }
            .overlay {
                if let shown {
                    Bar(x: (g.size.width - 2) * shown, width: 2, radius: 1, colors: [G.fg.opacity(0.5)], slide: reduceMotion ? nil : .linear(0.5))
                        .frame(height: 12)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Progreso")
        .accessibilityValue("\(Int((progress * 100).rounded())) por ciento" + side)
    }
}
