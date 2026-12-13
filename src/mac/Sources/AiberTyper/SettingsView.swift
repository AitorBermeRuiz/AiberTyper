import Accessibility
import ServiceManagement
import SwiftUI

/// The login item's real state. Nothing is copied: the system is read again on every `refresh`.
final class LoginItem: ObservableObject {
    @Published private(set) var status = SMAppService.Status.notRegistered
    @Published private(set) var error = ""

    /// `.notFound` also reads as off: the system reports it before the app registers itself.
    var on: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    /// The window hosting the settings view, so only this window becoming key refreshes the row.
    weak var window: NSWindow?

    /// Read when Ajustes appears, because the user can remove the login item in System Settings.
    func refresh() {
        status = SMAppService.mainApp.status
        error = ""
    }

    /// The typing panel and the import dialogs become key too; they must not wipe an unseen error.
    func refresh(for note: Notification) {
        guard let window, note.object as? NSWindow === window else { return }
        refresh()
    }

    func toggle() {
        let wanted = !on
        do {
            if wanted { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = ""
        } catch {
            self.error = (wanted ? "No se pudo activar: " : "No se pudo desactivar: ") + error.localizedDescription
        }
        // The checkbox goes back to the real state, whatever the call said.
        status = SMAppService.mainApp.status
    }
}

/// The tab shown in the settings window. `@StateObject` works without the SwiftUI macro plugin missing from this toolchain.
final class SettingsTab: ObservableObject {
    enum Tab: String, CaseIterable {
        case ajustes = "Ajustes", colecciones = "Colecciones", historial = "Historial", analisis = "Análisis", ranking = "Ranking"
    }
    @Published var tab: Tab
    /// Bar clicked in Historial, as an index into the last 20 rounds; nil means the latest one.
    @Published var bar: Int?
    /// Análisis tints the keycaps by time instead of misses.
    @Published var speed = false
    /// The front card in Análisis, in the order the coach ranks its tips.
    @Published var tip = 0
    @Published fileprivate var tipTurn: TipTurn?
    init(_ tab: Tab = .ajustes) { self.tab = tab }
}

/// The Ranking tab: the board shown and how its last load went. A nil language or collection follows the session's.
final class RankingState: ObservableObject {
    @Published var lang: Lang?
    @Published var collection: String?
    @Published var board: Leaderboard.Board?
    @Published var loading = false
    @Published var failed = false
    /// The last saved round when the settings window last became key (not `session.result`, which a new round clears). The window outlives a close, so a round typed
    /// meanwhile reloads the board only then; becoming key with no new round reloads nothing.
    @Published var round: Date?

    @MainActor func load(lang: Lang, collection: String, device: String?) async {
        board = nil
        failed = false
        loading = true
        let board = try? await Leaderboard.fetch(lang: lang, collection: collection, device: device)
        if Task.isCancelled { return } // a newer choice is loading, or the name was emptied
        self.board = board
        failed = board == nil
        loading = false
    }
}

fileprivate struct TipTurn: Equatable {
    let from: Int
    let count: Int
    let backward: Bool
}

/// Settings window: Ajustes, Colecciones, Historial, Análisis and Ranking tabs.
struct SettingsView: View {
    let session: Session
    let hotKey: String
    var onChangeHotKey: () -> Void
    var onImport: () -> Void
    var onOpenFolder: () -> Void
    /// Not private: the README screenshots pass `SettingsTab(.analisis)` to start on that tab.
    @StateObject var current = SettingsTab()
    @AppStorage("hideImportHelp") private var hideImportHelp = false
    @StateObject private var login = LoginItem()
    @StateObject private var ranking = RankingState()
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settled) private var settled

    private var muted: Color { G.muted(contrast) }
    private var border: Color { G.border(contrast) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(border).frame(height: 1).accessibilityHidden(true)
            Group {
                switch current.tab {
                case .ajustes: ajustes
                case .colecciones: colecciones
                case .historial: historial
                case .analisis: analisis
                case .ranking: rankingTab
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 640, height: 560)
        .background(G.bg)
        .foregroundStyle(G.fg)
        // The window outlives a close (`isReleasedWhenClosed = false`), so a reopen or coming back
        // from System Settings only shows up as this window becoming key again, not as a new appear.
        .background(WindowReader { login.window = $0 }.frame(width: 0, height: 0).allowsHitTesting(false))
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
            login.refresh(for: $0)
            if let window = login.window, $0.object as? NSWindow === window { ranking.round = session.rounds.last?.date }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 10) {
            // Same row as the traffic lights.
            HStack(spacing: 8) {
                G.logo
                G.label(current.tab.rawValue)
            }
            .frame(height: 28)
            HStack(spacing: 6) {
                tabButton(.ajustes, icon: "keyboard")
                tabButton(.colecciones, icon: "books.vertical")
                tabButton(.historial, icon: "chart.line.uptrend.xyaxis")
                tabButton(.analisis, icon: "lightbulb")
                tabButton(.ranking, icon: "trophy")
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(G.background.accessibilityHidden(true))
    }

    private func tabButton(_ tab: SettingsTab.Tab, icon: String) -> some View {
        let selected = current.tab == tab
        return HoverButton(action: { current.tab = tab }) { hovered in
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18)).frame(height: 22)
                Text(tab.rawValue).font(.system(size: 11, weight: selected ? .bold : .regular, design: .rounded))
            }
            .foregroundStyle(selected ? G.pink : G.muted(.increased))
            .frame(width: 84).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(G.pink.opacity(selected ? 0.18 : hovered ? 0.15 : 0)))
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Ajustes

    private var ajustes: some View {
        // The approval line and an error can push the tab past the window; then it scrolls instead of clipping.
        ViewThatFits(in: .vertical) {
            ajustesContent
            // Bottom first, so the error and the footer are on screen without needing a scroll.
            ScrollView { ajustesContent }.defaultScrollAnchor(.bottom)
        }
        .onAppear { login.refresh() }
    }

    private var ajustesContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            section("Atajo")
            line("Abrir el panel", "Funciona desde cualquier app.") {
                HStack(spacing: 10) {
                    Text(hotKey).font(G.mono(13).weight(.semibold))
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(muted.opacity(0.6), lineWidth: 1))
                        .accessibilityLabel("Atajo: \(hotKey)")
                    link("Cambiar", action: onChangeHotKey)
                }
            }
            section("Frases")
            line("Idioma", "Tab lo cambia en el panel.") {
                choice([Lang.es.label, Lang.en.label], selected: session.lang == .es ? 0 : 1) { _ in session.toggleLanguage() }
            }
            line("Colección activa", "Se elige en Colecciones o con Shift+Tab en el panel.") {
                link(session.collection.name + " ›") { current.tab = .colecciones }
            }
            section("Panel")
            checkbox("Mostrar tu marca en la barra de progreso", detail: "Una marca avanza al ritmo de tu media reciente.",
                     on: session.showsGhost) { session.showsGhost.toggle() }
            checkbox("Cursor que se desliza", detail: "El cursor se desliza de una letra a la siguiente.",
                     on: session.smoothCaret) { session.smoothCaret.toggle() }
            section("Importar")
            checkbox("Mostrar el formato al importar", on: !hideImportHelp) { hideImportHelp.toggle() }
            section("Inicio")
            VStack(alignment: .leading, spacing: 0) {
                checkbox("Abrir al iniciar sesión", on: login.on) { login.toggle() }
                if login.needsApproval {
                    HStack(spacing: 10) {
                        Text("Actívalo en Ajustes del Sistema, en Ítems de inicio.")
                            .font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
                        link("Abrir Ajustes del Sistema") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    .padding(.bottom, 10)
                }
                if !login.error.isEmpty {
                    Text(login.error).font(.system(size: 12, design: .rounded)).foregroundStyle(G.neon)
                        .padding(.bottom, 10).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            HStack {
                Text("Aiber Typer")
                Spacer()
                Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"))
            }
            .font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
        }
    }

    /// A capsule of labels with `selected` filled; `select` gets the index of another one when it is clicked.
    private func choice(_ labels: [String], selected: Int, select: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(labels.indices, id: \.self) { index in
                let on = index == selected
                HoverButton(action: { if !on { select(index) } }) { hovered in
                    Text(labels[index])
                        .font(.system(size: 12, weight: on ? .bold : .regular, design: .rounded))
                        .foregroundStyle(on ? G.bg : hovered ? G.fg : G.muted(.increased))
                        .padding(.horizontal, 12).padding(.vertical, 3)
                        .background(Capsule().fill(on ? G.pink : .clear))
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .overlay(Capsule().strokeBorder(muted.opacity(0.6), lineWidth: 1))
    }

    private func checkbox(_ title: String, detail: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        HoverButton(action: action) { _ in
            HStack(alignment: detail == nil ? .center : .top, spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(on ? G.bg : .clear)
                    .frame(width: 16, height: 16)
                    .background(RoundedRectangle(cornerRadius: 4).fill(on ? G.pink : .clear))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(on ? .clear : muted, lineWidth: 1))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, design: .rounded))
                    if let detail { Text(detail).font(.system(size: 12, design: .rounded)).foregroundStyle(muted) }
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func section(_ title: String) -> some View {
        Text(title.uppercased()).font(G.mono(11).weight(.semibold)).tracking(2).foregroundStyle(muted)
            .padding(.top, 22).padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }

    private func line<Control: View>(_ title: String, _ detail: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium, design: .rounded))
                Text(detail).font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
            }
            Spacer()
            control()
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(border).frame(height: 1).accessibilityHidden(true) }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        HoverButton(action: action) { hovered in
            Text(title).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(hovered ? G.neon : G.pink)
        }
    }

    // MARK: Colecciones

    private var colecciones: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(session.sortedCollections, id: \.id) { collectionRow($0) }
                }
                .padding(6)
            }
            .frame(height: 280)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(border, lineWidth: 1))
            .padding(.top, 20)
            ForEach(session.problems, id: \.self) { Text($0).font(.system(size: 12, design: .rounded)).foregroundStyle(G.neon) }
            HStack(spacing: 10) {
                pillButton("Importar…", primary: true, action: onImport)
                pillButton("Abrir carpeta", primary: false, action: onOpenFolder)
                Spacer()
                Text("☆ marca una colección como favorita").font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
            }
        }
    }

    private func collectionRow(_ collection: Collection) -> some View {
        let active = collection.id == session.collection.id
        let favorite = session.favorites.contains(collection.id)
        return HoverButton(action: { session.choose(collection) }) { hovered in
            HStack(spacing: 10) {
                Color.clear.frame(width: 16, height: 1) // room for the star button on top
                Text(collection.name).font(.system(size: 15, weight: active ? .bold : .regular, design: .rounded))
                if collection.id.hasPrefix("file:") {
                    Text(collection.id.dropFirst(5)).font(G.mono(11))
                        .foregroundStyle(active ? G.bg : G.muted(.increased))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(active ? G.bg : muted.opacity(0.6), lineWidth: 1))
                }
                Spacer()
                Text("\(collection.quotes(session.lang).count) frases" + (active ? " · activa" : ""))
                    .font(.system(size: 12, design: .rounded)).foregroundStyle(active ? G.bg : muted)
            }
            .foregroundStyle(active ? G.bg : G.fg)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 6).fill(active ? G.pink : hovered ? G.pink.opacity(0.15) : .clear))
        }
        .accessibilityAddTraits(active ? .isSelected : [])
        .overlay(alignment: .leading) {
            HoverButton(action: { session.toggleFavorite(collection) }) { hovered in
                Text(favorite ? "★" : "☆").font(.system(size: 14))
                    .foregroundStyle(active ? G.bg : favorite || hovered ? G.yellow : muted)
                    .frame(width: 16)
            }
            .padding(.leading, 12)
            .accessibilityLabel(favorite ? "Quitar \(collection.name) de favoritas" : "Marcar \(collection.name) como favorita")
        }
    }

    private func pillButton(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        HoverButton(action: action) { hovered in
            Text(title).font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(primary ? G.bg : hovered ? G.pink : G.fg)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(primary ? (hovered ? G.neon : G.pink) : .clear))
                .overlay(Capsule().strokeBorder(primary ? .clear : hovered ? G.pink : muted.opacity(0.6), lineWidth: 1))
                .contentShape(Capsule())
        }
    }

    // MARK: Historial

    private var historial: some View {
        let rounds = session.rounds, recent = session.recentWPMs
        // The streak, the calendar and the speed section are taller than the window.
        return ScrollView { VStack(alignment: .leading, spacing: 0) {
            if rounds.isEmpty {
                Text("Todavía no hay rondas. Pulsa \(hotKey) para practicar.")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(muted).padding(.top, 22)
            } else {
                HStack(spacing: 34) {
                    stat("\(session.streak())", "racha actual", color: G.fg)
                    stat("\(session.bestStreak)", "mejor racha", color: G.fg)
                }
                .padding(.top, 22)
                ActivityCalendar(perDay: session.roundsPerDay, muted: muted, border: border).padding(.top, 14)
                section("Logros")
                // Two per row: the 12 names and their dates or rules fit the width. Not lazy, so every row lays out at once.
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 12) {
                    let items = session.achievements
                    ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { i in
                        GridRow {
                            achievementItem(items[i].achievement, earned: items[i].date)
                            if i + 1 < items.count { achievementItem(items[i + 1].achievement, earned: items[i + 1].date) }
                        }
                    }
                }
                .padding(.bottom, 4)
                section("Velocidad")
                HStack(spacing: 34) {
                    stat("\(Int((recent.reduce(0, +) / Double(recent.count)).rounded()))", "media últimas \(recent.count)")
                    ForEach([Lang.es, Lang.en], id: \.self) { lang in
                        if let wpm = History.record(rounds, lang: lang) {
                            stat("\(Int(wpm.rounded()))", "récord \(lang.label)")
                        }
                    }
                    stat("\(Int((rounds.map(\.accuracy).reduce(0, +) / Double(rounds.count) * 100).rounded()))%", "precisión media")
                    stat("\(rounds.count)", rounds.count == 1 ? "ronda" : "rondas")
                }
                if recent.count > 1 {
                    let selected = current.bar.flatMap { recent.indices.contains($0) ? $0 : nil } ?? recent.count - 1
                    WPMBars(wpms: recent, height: 90, selected: selected) { current.bar = $0 }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                        .overlay(alignment: .bottom) { Rectangle().fill(border).frame(height: 1).allowsHitTesting(false) }
                    roundDetail(Array(rounds.suffix(recent.count))[selected], latest: selected == recent.count - 1,
                                average: recent.reduce(0, +) / Double(recent.count))
                }
                VStack(spacing: 0) {
                    ForEach(Array(rounds.suffix(3).reversed().enumerated()), id: \.offset) { _, r in
                        HStack {
                            Text(Self.when(r.date)).foregroundStyle(muted).frame(width: 120, alignment: .leading)
                            Text(r.lang.label)
                            Spacer()
                            Text("\(Int(r.wpm.rounded())) ppm").font(G.mono(13).weight(.semibold)).frame(width: 80, alignment: .trailing)
                            Text("\(Int((r.accuracy * 100).rounded()))%").font(G.mono(13).weight(.semibold)).frame(width: 60, alignment: .trailing)
                        }
                        .font(.system(size: 13, design: .rounded))
                        .padding(.vertical, 7)
                        .overlay(alignment: .bottom) { Rectangle().fill(border).frame(height: 1).accessibilityHidden(true) }
                    }
                }
                .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading) }
    }

    /// One achievement of the Historial list: earned ones with the date of the round, the rest dimmed with their rule.
    private func achievementItem(_ achievement: Achievement, earned date: Date?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(achievement.name).font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(date == nil ? muted : G.fg)
            Text(date.map { $0.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es"))) }
                ?? achievement.rule)
                .font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The numbers of the round whose bar is selected.
    private func roundDetail(_ r: RoundResult, latest: Bool, average: Double) -> some View {
        let delta = Int((r.wpm - average).rounded())
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Self.when(r.date) + " · " + r.lang.label).font(.system(size: 12, weight: .semibold, design: .rounded))
                if latest { Text("última ronda").font(.system(size: 12, design: .rounded)).foregroundStyle(muted) }
                Spacer()
                Text("Haz clic en una barra para ver esa ronda").font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
            }
            HStack(spacing: 34) {
                stat("\(Int(r.wpm.rounded()))", "ppm")
                stat("\(Int((r.accuracy * 100).rounded()))%", "precisión")
                stat("\(Int(r.seconds.rounded()))s", "tiempo")
                stat("\(delta >= 0 ? "+" : "−")\(abs(delta))", "sobre tu media")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(border, lineWidth: 1))
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ caption: String, color: Color = G.pink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(G.mono(26).bold()).foregroundStyle(color)
            Text(caption).font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Análisis

    private var analisis: some View {
        let tips = Array(session.stats.tips.prefix(4))
        let selected = min(current.tip, max(0, tips.count - 1))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                section("Teclas")
                Spacer()
                choice(["Fallos", "Velocidad"], selected: current.speed ? 1 : 0) { current.speed = $0 == 1 }.padding(.bottom, 8)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(KeyStats.rows.enumerated()), id: \.offset) { row, letters in
                    HStack(spacing: 6) {
                        ForEach(letters, id: \.self) { keycap(String($0)) }
                    }
                    .padding(.leading, [0, 13, 39][row]) // a quarter and three quarters of a key, like a keyboard
                }
            }
            section("Dedos")
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(KeyStats.fingerNames.indices, id: \.self) { fingerBar($0).padding(.leading, $0 == 4 ? 46 : 0) }
                }
                Text("Mano izquierda \(handPercent(left: true)) · Mano derecha \(handPercent(left: false))")
                    .font(.system(size: 12, design: .rounded)).foregroundStyle(muted)
            }
            section("Consejos")
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) {
                    if tips.count > 1 {
                        HStack(spacing: 8) {
                            tipButton(backward: true, tips: tips)
                            Text("\(selected + 1) / \(tips.count)")
                                .font(G.mono(12).weight(.medium)).foregroundStyle(muted)
                                .accessibilityLabel("Consejo \(selected + 1) de \(tips.count)")
                            tipButton(backward: false, tips: tips)
                        }
                        .padding(.top, 12) // center on the heading, not its asymmetric padding
                    }
                }
            if tips.isEmpty {
                Text("Todavía no hay suficientes datos. Los consejos aparecen cuando una tecla falla o tarda más que el resto.")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(muted)
            } else {
                tipDeck(tips, selected: selected)
            }
        }
        .onChange(of: tips.count) {
            current.tipTurn = nil
            if current.tip != selected { current.tip = selected }
        }
    }

    private func tipButton(backward: Bool, tips: [String]) -> some View {
        let label = backward ? "Consejo anterior" : "Consejo siguiente"
        return HoverButton(action: {
            let from = min(current.tip, tips.count - 1)
            let target = (from + tips.count + (backward ? -1 : 1)) % tips.count
            current.tipTurn = TipTurn(from: from, count: tips.count, backward: backward)
            current.tip = target
            AccessibilityNotification.Announcement("Consejo \(target + 1) de \(tips.count). \(tips[target])").post()
        }) { hovered in
            Image(systemName: backward ? "chevron.left" : "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(G.pink)
                .frame(width: 28, height: 24)
                .background(G.pink.opacity(hovered ? 0.18 : 0), in: Capsule())
                .overlay(Capsule().strokeBorder(hovered ? G.pink : border))
                .contentShape(Capsule())
        }
        .accessibilityLabel(label)
        .help(label)
    }

    private func tipDeck(_ tips: [String], selected: Int) -> some View {
        let turn = current.tipTurn.flatMap { $0.count == tips.count ? $0 : nil }
        let outline = border
        // Size the deck to the tallest tip. Only the front card reads or takes part in accessibility.
        return ZStack {
            ForEach(tips, id: \.self) { Self.tipContent($0) }
        }
        .hidden()
        .accessibilityHidden(true)
        .overlay {
            if settled || reduceMotion || tips.count == 1 {
                Self.tipStack(tips, selected: selected, turn: nil, progress: 1, outline: outline)
            } else {
                Color.clear.keyframeAnimator(initialValue: CGFloat(1), trigger: turn) { _, progress in
                    Self.tipStack(tips, selected: selected, turn: turn, progress: progress, outline: outline)
                } keyframes: { _ in
                    MoveKeyframe(0)
                    LinearKeyframe(1, duration: 0.56)
                }
            }
        }
        .allowsHitTesting(false)
        .padding(.bottom, CGFloat(tips.count - 1) * 8)
    }

    nonisolated private static func tipStack(_ tips: [String], selected: Int, turn: TipTurn?, progress: CGFloat,
                                             outline: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13)
        let phase = turn == nil ? 1 : progress
        let ease = phase * phase * (3 - 2 * phase)
        let backward = turn?.backward == true
        let fold = backward ? 1 - phase : phase
        return ZStack {
            ForEach(Array(tips.enumerated()), id: \.element) { index, tip in
                let start = (index - (turn?.from ?? selected) + tips.count) % tips.count
                let end = (index - selected + tips.count) % tips.count
                let depth = CGFloat(start) + CGFloat(end - start) * ease
                let turning = turn != nil && (backward ? end == 0 : start == 0)
                let lift = turning && fold > 0 && fold < 1 ? sin(.pi * fold) : 0
                let rise = !turning && end == 0 ? 8 * sin(.pi * phase) : 0
                let oldFace = start == 0 ? max(0, 1 - phase / 0.24) : 0
                let newFace = end == 0 ? max(0, (phase - 0.55) / 0.45) : 0
                let light = max(0.24, 1 - Double(depth) * 0.26) + Double(lift) * 0.2
                // Swap the turning card's stacking order while it is lifted and almost edge-on.
                let order = turning ? (fold < 0.53 ? 1.0 : -Double(tips.count)) : -Double(depth)
                tipContent(tip)
                    .opacity(max(oldFace, newFace))
                    .frame(maxHeight: .infinity)
                    .background {
                        shape.fill(G.bg)
                            .overlay {
                                shape.fill(RadialGradient(colors: [G.neon.opacity(0.25 * light), .clear],
                                                          center: .topLeading, startRadius: 0, endRadius: 300))
                            }
                            .overlay {
                                shape.strokeBorder(LinearGradient(colors: [G.pink.opacity(light), outline,
                                                                           G.neon.opacity(0.7 * light)],
                                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                            .shadow(color: G.neon.opacity(0.24 * light), radius: 9, y: 3)
                    }
                    .scaleEffect(1 - depth * 0.05 + lift * 0.06)
                    .rotation3DEffect(.degrees(Double(-lift * 67)), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
                    .offset(y: depth * 8 - lift * 34 - rise)
                    .zIndex(order)
                    .accessibilityHidden(end != 0)
            }
        }
        .padding(24).clipped().padding(-24) // reserve space for the lifted rim without moving the layout
    }

    nonisolated private static func tipContent(_ tip: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "lightbulb")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(G.pink)
                .frame(width: 34, height: 34)
                .background(G.pink.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            Text(tip)
                .font(.system(size: 13, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(minHeight: 64)
    }

    // MARK: Ranking

    private var rankingTab: some View {
        let lang = ranking.lang ?? session.lang
        let collection = ranking.collection
            ?? (Collection.builtIn.contains { $0.id == session.collection.id } ? session.collection.id : Collection.general.id)
        // No name, no request: nothing leaves the Mac while the user is not taking part.
        let named = !session.rankingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            section("Participar")
            line("Nombre", "Vacío: no participas. Solo cuentan las rondas de colecciones integradas con un 95 % de precisión o más.") {
                TextField("Tu nombre", text: Binding(get: { session.rankingName }, set: { session.rankingName = $0 }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .rounded))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(muted.opacity(0.6), lineWidth: 1))
                    .frame(width: 180)
                    .onChange(of: session.rankingName) {
                        // Unicode scalars, as the server counts them.
                        let scalars = session.rankingName.unicodeScalars
                        if scalars.count > 24 { session.rankingName = String(scalars.prefix(24)) }
                    }
            }
            HStack(alignment: .lastTextBaseline, spacing: 14) {
                section("Mejores rondas")
                Spacer()
                Menu {
                    ForEach(Collection.builtIn, id: \.id) { c in Button(c.name) { ranking.collection = c.id } }
                } label: {
                    Text((Collection.builtIn.first { $0.id == collection }?.name ?? "") + " ▾")
                        .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(G.pink)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                choice([Lang.es.label, Lang.en.label], selected: lang == .es ? 0 : 1) { ranking.lang = $0 == 0 ? .es : .en }
            }
            .padding(.bottom, 8)
            if !named {
                rankingNote("Escribe un nombre para participar y ver el ranking.")
            } else if let board = ranking.board {
                if board.top.isEmpty {
                    rankingNote("Todavía nadie en este ranking.")
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(board.top, id: \.rank) { rankingRow($0) }
                            if let me = board.me {
                                Rectangle().fill(muted).frame(height: 1).padding(.vertical, 6).accessibilityHidden(true)
                                rankingRow(me)
                            }
                        }
                    }
                }
            } else if ranking.failed {
                rankingNote("No se pudo cargar el ranking.", color: G.neon)
            } else if ranking.loading {
                rankingNote("Cargando…")
            }
        }
        .task(id: "\(lang.rawValue)/\(collection)/\(named)/\(ranking.round?.timeIntervalSince1970 ?? 0)") {
            if named { await ranking.load(lang: lang, collection: collection, device: session.rankingDevice) }
        }
    }

    private func rankingNote(_ text: String, color: Color? = nil) -> some View {
        Text(text).font(.system(size: 13, design: .rounded)).foregroundStyle(color ?? muted).padding(.top, 8)
    }

    /// One ranking line; this Mac's own row in pink.
    private func rankingRow(_ row: Leaderboard.Row) -> some View {
        HStack {
            Text("\(row.rank)").font(G.mono(13)).foregroundStyle(row.mine ? G.pink : muted).frame(width: 36, alignment: .leading)
            Text(row.name).font(.system(size: 13, weight: row.mine ? .bold : .regular, design: .rounded))
            Spacer()
            Text("\(Int(row.wpm.rounded())) ppm").font(G.mono(13).weight(.semibold)).frame(width: 80, alignment: .trailing)
        }
        .foregroundStyle(row.mine ? G.pink : G.fg)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Rectangle().fill(border).frame(height: 1).accessibilityHidden(true) }
        .accessibilityElement(children: .combine)
    }

    /// One key of the heat map: the more it fails, the stronger the fill, full at 20 % of misses. With Velocidad on,
    /// the slower than the mean, the stronger, full at 50 % slower and empty when faster.
    private func keycap(_ key: String) -> some View {
        let speed = current.speed
        let percent = (speed ? session.stats.slowness(key) : session.stats.missRate(key)).map { Int(($0 * 100).rounded()) }
        let label = percent.map { !speed ? "\($0)%" : $0 > 0 ? "+\($0)%" : $0 < 0 ? "−\(-$0)%" : "0%" }
        let said = percent.map { !speed ? "falla el \($0)%" : $0 < 0 ? "un \(-$0)% más rápida" : "un \($0)% más lenta" }
        return VStack(spacing: 1) {
            Text(key.uppercased()).font(G.mono(14).weight(.semibold)).foregroundStyle(percent == nil ? muted : G.fg)
            if let label { Text(label).font(G.mono(10)) }
        }
        .frame(width: 46, height: 42)
        // 0.8 at most: the text on solid neon falls under 4.5:1 contrast.
        .background(RoundedRectangle(cornerRadius: 6).fill(G.neon.opacity(0.8 * (speed ? min(max(Double(percent ?? 0) / 50, 0), 1) : Self.heat(percent)))))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(border, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(key.uppercased()): " + (said ?? "sin datos suficientes"))
    }

    /// One finger's bar: as tall and as red as a keycap with the same miss rate would be.
    private func fingerBar(_ finger: Int) -> some View {
        let percent = session.stats.missRate(finger: finger).map { Int(($0 * 100).rounded()) }
        let name = KeyStats.fingerNames[finger]
        return VStack(spacing: 4) {
            Text(percent.map { "\($0)%" } ?? " ").font(G.mono(10))
            RoundedRectangle(cornerRadius: 4).fill(G.neon.opacity(0.8 * Self.heat(percent)))
                .frame(height: 24 * Self.heat(percent))
                .frame(width: 46, height: 24, alignment: .bottom)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(border, lineWidth: 1))
            Text(name.prefix { $0 != " " }.capitalized).font(.system(size: 11, design: .rounded)).foregroundStyle(muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name.prefix(1).uppercased() + name.dropFirst() + (percent.map { ": \($0)% de fallos" } ?? ": sin datos suficientes"))
    }

    private func handPercent(left: Bool) -> String {
        session.stats.missRate(left: left).map { "\(Int(($0 * 100).rounded()))%" } ?? "sin datos"
    }

    /// How strong a miss rate looks, from 0 to 1: full at 20 %.
    private static func heat(_ percent: Int?) -> Double { min(Double(percent ?? 0) / 20, 1) }

    /// "Hoy, 22:41", "Ayer, 19:05" or "3 oct, 18:20".
    private static func when(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return "Hoy, \(time)" }
        if Calendar.current.isDateInYesterday(date) { return "Ayer, \(time)" }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es"))) + ", \(time)"
    }
}

/// Day hovered or clicked (pinned) in the activity calendar, as an index into its days.
final class DayPick: ObservableObject {
    @Published var hovered: Int?
    @Published var pinned: Int?
}

/// Activity calendar: one column per week, oldest left, the current week cut at today; each day tinted by its rounds.
private struct ActivityCalendar: View {
    let perDay: [Date: Int]
    let muted: Color, border: Color
    @StateObject private var pick = DayPick()

    static let cell: CGFloat = 16, step: CGFloat = 20, inset: CGFloat = 24 // weekday initials (16) + gap (8)
    /// Weeks that fit the Historial width: the 640 pt window minus its 28 pt margins and the initials.
    static let weeks = Int((640 - 2 * 28 - inset + step - cell) / step)
    /// Room around the Canvas for the outlines of the edge cells, which it would clip.
    static let edge: CGFloat = 3

    var body: some View {
        let cal = Calendar.current
        var es = Calendar(identifier: .gregorian)
        es.locale = Locale(identifier: "es") // symbols only: the locale would also change firstWeekday
        let today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .weekOfYear, value: 1 - Self.weeks, to: cal.dateInterval(of: .weekOfYear, for: today)!.start)!
        // Stepped by calendar days, never 86 400 s, so a daylight-saving day keeps its place.
        let days = (0..<Self.weeks * 7).map { cal.startOfDay(for: cal.date(byAdding: .day, value: $0, to: start)!) }.filter { $0 <= today }
        let counts = days.map { perDay[$0] ?? 0 }
        let months = days.indices.filter { cal.component(.day, from: days[$0]) == 1 }
        let practiced = counts.filter { $0 > 0 }.count
        let shown = pick.pinned ?? pick.hovered

        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                ForEach(months, id: \.self) { i in
                    Text(days[i].formatted(Date.FormatStyle(locale: Locale(identifier: "es"), calendar: cal).month(.abbreviated)).replacingOccurrences(of: ".", with: ""))
                        .offset(x: CGFloat(i / 7) * Self.step)
                }
            }
            .font(.system(size: 11, design: .rounded)).foregroundStyle(muted)
            .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16, alignment: .topLeading)
            .padding(.leading, Self.inset)
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { row in
                        Text(row % 2 == 0 && row < 6 ? es.veryShortStandaloneWeekdaySymbols[(cal.firstWeekday - 1 + row) % 7] : "")
                            .frame(width: Self.cell, height: Self.cell, alignment: .leading)
                    }
                }
                .font(.system(size: 10, design: .rounded)).foregroundStyle(muted)
                Canvas { ctx, _ in
                    for (i, n) in counts.enumerated() {
                        ctx.fill(Path(roundedRect: rect(i), cornerRadius: 3), with: .color(n == 0 ? border : G.neon.opacity(Self.tint(n))))
                    }
                    // Today in fg, the pinned day in pink.
                    for (i, color) in [(counts.count - 1, G.fg), (pick.pinned ?? -1, G.pink)] where counts.indices.contains(i) {
                        ctx.stroke(Path(roundedRect: rect(i).insetBy(dx: -1.75, dy: -1.75), cornerRadius: 4.5), with: .color(color), lineWidth: 1.5)
                    }
                }
                .frame(width: CGFloat(Self.weeks) * Self.step - 4 + 2 * Self.edge, height: 7 * Self.step - 4 + 2 * Self.edge)
                .padding(-Self.edge)
                .onContinuousHover { phase in
                    var i: Int?
                    if case .active(let p) = phase { i = index(p, count: counts.count) }
                    if pick.hovered != i { pick.hovered = i }
                    (i == nil ? NSCursor.arrow : NSCursor.pointingHand).set()
                }
                .onTapGesture { p in
                    guard let i = index(p, count: counts.count) else { return }
                    pick.pinned = pick.pinned == i ? nil : i
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Actividad: \(practiced) \(practiced == 1 ? "día practicado" : "días practicados") en las últimas \(Self.weeks) semanas")
            HStack(spacing: 6) {
                ForEach([(0, "0"), (1, "1–2"), (3, "3–5"), (6, "6+ rondas")], id: \.0) { n, label in
                    RoundedRectangle(cornerRadius: 3).fill(n == 0 ? border : G.neon.opacity(Self.tint(n))).frame(width: 12, height: 12)
                    Text(label).padding(.trailing, 8)
                }
            }
            .font(.system(size: 11, design: .rounded)).foregroundStyle(muted)
            .padding(.top, 10).padding(.leading, Self.inset)
            .accessibilityHidden(true)
        }
        .overlay(alignment: .topLeading) {
            if let i = shown, i < days.count {
                // Left half: the label starts at the cell; right half: it ends there, so it never leaves the window.
                let left = i / 7 < Self.weeks / 2
                let x = Self.inset + CGFloat(i / 7) * Self.step + (left ? 0 : Self.cell), y = 16 + CGFloat(i % 7) * Self.step - 4
                Text("\(days[i].formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es")))): \(counts[i]) \(counts[i] == 1 ? "ronda" : "rondas")")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(G.bg)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(G.fg))
                    .fixedSize()
                    .frame(width: 0, height: 0, alignment: left ? .bottomLeading : .bottomTrailing) // that corner on the point
                    .offset(x: x, y: y)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Fill opacity of a day with rounds: 1–2, 3–5, 6 or more. 0.8 at most, like the Análisis keycaps.
    static func tint(_ rounds: Int) -> Double { rounds <= 2 ? 0.3 : rounds <= 5 ? 0.55 : 0.8 }

    /// Cell `i` in Canvas coordinates: column i / 7, row i % 7.
    private func rect(_ i: Int) -> CGRect {
        CGRect(x: Self.edge + CGFloat(i / 7) * Self.step, y: Self.edge + CGFloat(i % 7) * Self.step, width: Self.cell, height: Self.cell)
    }

    /// The day under a hover or tap point (gaps count as the cell before them), nil outside the days shown.
    /// The handlers sit after `.padding(-edge)`, so their points already start at cell 0, without the edge.
    private func index(_ p: CGPoint, count: Int) -> Int? {
        let col = Int((p.x / Self.step).rounded(.down)), row = Int((p.y / Self.step).rounded(.down))
        guard p.x >= 0, p.y >= 0, col < Self.weeks, row < 7, col * 7 + row < count else { return nil }
        return col * 7 + row
    }
}

/// The window SwiftUI hosts this view in. Zero-sized: it is only here to be told the window.
private struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    final class Probe: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.onWindow = onWindow
        return probe
    }

    func updateNSView(_ probe: Probe, context: Context) { probe.onWindow = onWindow }
}
