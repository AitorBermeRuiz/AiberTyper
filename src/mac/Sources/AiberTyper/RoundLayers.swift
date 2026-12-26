import AppKit
import Observation
import SwiftUI

// What a keystroke changes on the card: the line being typed, the live stats and the progress bar. Each is a view with a
// layer of its own that `RoundFeed` updates directly, since a SwiftUI update lays out the whole card on every key, which
// was most of what typing cost. Everything else, down to the size and place of these views, is SwiftUI's.

/// Follows the round being typed and tells the views that draw it. It publishes only `page`, so SwiftUI updates the card
/// when other lines come into view, not on every keystroke.
final class RoundFeed: ObservableObject {
    /// What the card shows of the round apart from the typing itself.
    struct Page: Equatable {
        var round = -1
        /// The lines around the cursor (see `lineWindow`); the ones before and after the focus are dimmed and still.
        var before: [TextRun]?, focus = 0..<0, after: [TextRun]?
        var source: String?
    }

    let session: Session
    @Published private(set) var page = Page()
    private(set) var target: [Character] = [], typed: [Character] = [], lines: [Range<Int>] = []
    private let followers = NSHashTable<NSView>.weakObjects()
    /// Ticks twice a second so WPM and the ghost keep moving while you pause; stopped while hidden or not started.
    private var timer: Timer?

    init(session: Session) {
        self.session = session
        read()
        watch()
        Self.current = self
        if running { startTicking() } // the card comes back from the picker with the round under way
    }

    deinit { timer?.invalidate() }

    func add(_ follower: NSView & RoundFollower) { followers.add(follower) }

    /// The round is on screen and started.
    var running: Bool { session.visible && session.round.elapsed() != nil }

    func runs(line: Int) -> [TextRun] {
        guard lines.indices.contains(line) else { return [] }
        return markRuns(target, typed: typed, in: lines[line]).map { TextRun(text: String(target[$0.range]), mark: $0.mark) }
    }

    /// The feed on screen: a keystroke updates it at once, so what it changes reaches the screen in a single commit.
    private(set) static weak var current: RoundFeed?

    /// Shows a change not shown yet.
    func update() {
        guard stale else { return }
        read()
        tell(tick: false)
        watch()
    }

    private var stale = false

    /// Observation fires once per registration, before the change, so `update` registers again.
    private func watch() {
        stale = false
        withObservationTracking { _ = (session.round, session.visible, session.smoothCaret, session.showsGhost) } onChange: { [weak self] in
            self?.stale = true
            DispatchQueue.main.async { self?.update() }
        }
    }

    private func read() {
        let round = session.round
        if page.round != session.roundNumber {
            target = Array(round.target)
            lines = wrapLines(round.target, width: G.charsPerLine)
        }
        typed = Array(round.typed)
        let window = lineWindow(lines, cursor: typed.count), source = round.source
        if page.round != session.roundNumber || page.focus != window.focus || page.source != source {
            page = Page(round: session.roundNumber, before: window.before.map(runs(line:)), focus: window.focus, after: window.after.map(runs(line:)),
                        source: source)
        }
    }

    private func startTicking() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tell(tick: true) }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tell(tick: Bool) {
        if running, timer == nil {
            startTicking()
            return tell(tick: true) // the first keystroke is the first tick
        }
        if !running { timer?.invalidate(); timer = nil }
        for follower in followers.allObjects { (follower as? RoundFollower)?.follow(tick: tick) }
    }
}

/// A view that draws part of the round. `follow` runs after every change of it, and on every tick.
protocol RoundFollower: AnyObject {
    func follow(tick: Bool)
}

/// Characters of a line drawn alike.
struct TextRun: Equatable {
    var text: String
    var mark: Mark
}

/// Text drawn as SwiftUI draws it, on the same pixels.
enum Ink {
    static let typed = NSFont.monospacedSystemFont(ofSize: G.textSize, weight: .regular)
    static let value = NSFont.monospacedSystemFont(ofSize: 28, weight: .semibold) // SwiftUI's `bold()`
    static let small = NSFont.monospacedSystemFont(ofSize: 10, weight: .medium)
    static let caption: NSFont = {
        let font = NSFont.systemFont(ofSize: 12)
        return font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 12) } ?? font
    }()

    /// Resolved once: it takes longer than drawing a line.
    static func color(_ color: Color) -> CGColor {
        if let known = colors[color] { return known }
        let resolved = color.resolve(in: EnvironmentValues()).cgColor
        colors[color] = resolved
        return resolved
    }
    private static var colors: [Color: CGColor] = [:]

    static func styled(_ text: String, _ font: NSFont, _ color: Color) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): Self.color(color)])
    }

    static func width(_ text: String, _ font: NSFont) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }

    /// Height of a line of text, and its baseline from the top.
    static func height(_ font: NSFont) -> CGFloat { baseline(font) + (-font.descender).rounded(.up) }
    static func baseline(_ font: NSFont) -> CGFloat { font.ascender.rounded() }

    /// Draws one line with its top-left corner at `origin` of a context with y pointing down.
    static func draw(_ text: NSAttributedString, _ font: NSFont, at origin: CGPoint, in context: CGContext) {
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: origin.x, y: origin.y + baseline(font))
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
    }

    /// `x` on the pixel grid of the screen: a Text starts and ends its backgrounds in the pixel below, and its size goes up to the next.
    static func snap(_ x: CGFloat, _ rule: FloatingPointRoundingRule, scale: CGFloat) -> CGFloat { (x * scale).rounded(rule) / scale }
    static func scale(_ context: CGContext) -> CGFloat { max(1, abs(context.userSpaceToDeviceSpaceTransform.a)) }

    /// One line of the round. With `block` the cursor character carries its own pink block: the sliding caret is off.
    static func draw(_ runs: [TextRun], block: Bool, contrast: ColorSchemeContrast, in context: CGContext) {
        let line = NSMutableAttributedString()
        var column = 0
        for run in runs {
            let ink: Color, behind: Color?
            switch run.mark {
            case .correct: (ink, behind) = (G.fg, nil)
            case .wrong: (ink, behind) = (G.neon, G.neon.opacity(0.2))
            case .cursor: (ink, behind) = (G.bg, block ? G.pink : nil)
            case .pending: (ink, behind) = (G.pending(contrast), nil)
            }
            line.append(styled(run.text, typed, ink))
            if let behind {
                context.setFillColor(color(behind))
                let left = snap(CGFloat(column) * G.advance, .down, scale: scale(context))
                let right = snap(CGFloat(column + run.text.count) * G.advance, .down, scale: scale(context))
                context.fill(CGRect(x: left, y: 0, width: right - left, height: typed.ascender - typed.descender))
            }
            column += run.text.count
        }
        draw(line, typed, at: .zero, in: context)
    }

    /// The live stats: each value over its caption. `values` are WPM and accuracy.
    static func draw(_ values: [String], contrast: ColorSchemeContrast, in context: CGContext) {
        for (x, value, name) in cells(values, scale: scale(context)) {
            context.saveGState()
            context.clip(to: CGRect(x: x, y: 0, width: (CGFloat(value.count) * valueAdvance).rounded(.up), height: height(Self.value))) // as a Text does
            draw(styled(value, Self.value, G.pink), Self.value, at: CGPoint(x: x, y: 0), in: context)
            context.restoreGState()
            draw(styled(name, caption, G.muted(contrast)), caption, at: CGPoint(x: x, y: height(Self.value) + 2), in: context)
        }
    }

    /// Where each cell of the live stats starts: 28 pt after the one before it.
    static func cells(_ values: [String], scale: CGFloat) -> [(x: CGFloat, value: String, name: String)] {
        var x: CGFloat = 0
        return zip(values, captions).map { value, name in
            defer { x += snap(max(CGFloat(value.count) * valueAdvance, name.width), .up, scale: scale) + 28 }
            return (x, value, name.text)
        }
    }
    private static let captions = ["ppm", "precisión"].map { (text: $0, width: width($0, caption)) }
    private static let valueAdvance = width("0", value)
}

/// A picture that `paint` draws with Core Graphics, y pointing down. A SwiftUI `Canvas` would draw it on the GPU: the first
/// one starts Metal, which costs more than the rest of the card. The README renders cannot draw AppKit views and use one.
struct Drawn: View {
    let paint: (CGContext, CGSize) -> Void
    @Environment(\.settled) private var settled

    var body: some View {
        if settled {
            Canvas { context, size in context.withCGContext { paint($0, size) } }
        } else {
            Layer(paint: paint)
        }
    }

    private struct Layer: NSViewRepresentable {
        let paint: (CGContext, CGSize) -> Void

        func makeNSView(context: Context) -> Frame { Frame() }
        func updateNSView(_ view: Frame, context: Context) {
            view.picture.paint = { context, size in
                context.clip(to: CGRect(origin: .zero, size: size)) // as a Canvas does
                paint(context, size)
            }
            view.picture.needsDisplay = true
        }
    }

    private final class Frame: NSView {
        let picture = DrawnView()

        init() {
            super.init(frame: .zero)
            addSubview(picture)
        }

        required init?(coder: NSCoder) { fatalError("Frame is created in code") }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); picture.fill(self) }
    }
}

/// A layer with what `paint` draws, redrawn only when asked.
final class DrawnView: NSView {
    /// Room for letters that lean out of the view's frame.
    static let margin: CGFloat = 4
    var paint: (CGContext, CGSize) -> Void = { _, _ in }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("DrawnView is created in code") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.translateBy(x: Self.margin, y: Self.margin)
        paint(context, bounds.insetBy(dx: Self.margin, dy: Self.margin).size)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true // another screen has another pixel grid
    }

    /// Fills `view`, margins aside.
    func fill(_ view: NSView) {
        let frame = view.bounds.insetBy(dx: -Self.margin, dy: -Self.margin)
        if frame != self.frame { self.frame = frame; needsDisplay = true }
    }
}

/// A line in focus: its text over the sliding caret.
struct LiveLine: View {
    @ObservedObject var feed: RoundFeed
    let index: Int
    @Environment(\.settled) private var settled
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // An unseen character gives the line its size.
        Text(" ").font(G.mono(G.textSize)).lineLimit(1).hidden().frame(maxWidth: .infinity, alignment: .leading).overlay {
            if settled {
                let runs = feed.runs(line: index), smooth = feed.session.smoothCaret
                let caret = feed.lines[index].contains(feed.typed.count) ? feed.typed.count - feed.lines[index].lowerBound : nil
                if smooth, let caret { Bar(x: CGFloat(caret) * G.advance, width: G.advance, radius: 3, colors: [G.pink]) }
                Drawn { context, _ in Ink.draw(runs, block: !smooth, contrast: contrast, in: context) }
            } else {
                Layers(feed: feed, index: index)
            }
        }
    }

    private struct Layers: NSViewRepresentable {
        let feed: RoundFeed
        let index: Int

        func makeNSView(context: Context) -> LineView { LineView(feed) }
        func updateNSView(_ view: LineView, context: Context) {
            view.show(line: index, contrast: context.environment.colorSchemeContrast, reduceMotion: context.environment.accessibilityReduceMotion)
        }
    }
}

final class LineView: NSView, RoundFollower {
    private let feed: RoundFeed
    private let caret = BarView(), text = DrawnView()
    private var index = 0, contrast = ColorSchemeContrast.standard, reduceMotion = false
    private var runs: [TextRun] = [], block = false
    private static let pink = [G.pink.resolve(in: EnvironmentValues())]

    init(_ feed: RoundFeed) {
        self.feed = feed
        super.init(frame: .zero)
        caret.isHidden = true
        addSubview(caret)
        addSubview(text)
        text.paint = { [unowned self] context, size in
            context.clip(to: CGRect(origin: .zero, size: size)) // an accent over the capitals stays in its line, as in a Text
            Ink.draw(runs, block: block, contrast: contrast, in: context)
        }
        feed.add(self)
    }

    required init?(coder: NSCoder) { fatalError("LineView is created in code") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        caret.frame = bounds
        text.fill(self)
    }

    func show(line: Int, contrast: ColorSchemeContrast, reduceMotion: Bool) {
        if contrast != self.contrast { text.needsDisplay = true }
        (index, self.contrast, self.reduceMotion) = (line, contrast, reduceMotion)
        follow(tick: false)
    }

    func follow(tick: Bool) {
        guard feed.lines.indices.contains(index) else { return }
        let runs = feed.runs(line: index), smooth = feed.session.smoothCaret
        if runs != self.runs || block == smooth {
            (self.runs, block) = (runs, !smooth)
            text.needsDisplay = true
        }
        // The caret behind the current character, placed with the monospaced advance; it slides along its line (S11),
        // and an 80 ms slide retargeted on each keystroke is never behind the typing (S12). One caret per line:
        // moving to another line (or scrolling the window) shows a new one, so it jumps.
        let line = feed.lines[index], here = smooth && line.contains(feed.typed.count)
        if here {
            caret.show(x: CGFloat(feed.typed.count - line.lowerBound) * G.advance, width: G.advance, radius: 3, colors: Self.pink, glow: nil,
                       slide: caret.isHidden || reduceMotion ? nil : .easeOut(0.08))
        }
        caret.isHidden = !here
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilityValue() -> Any? { runs.map(\.text).joined() }
}

/// Live WPM and accuracy.
struct LiveStats: View {
    @ObservedObject var feed: RoundFeed
    @Environment(\.settled) private var settled
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // Unseen text gives the stats their size.
        VStack(alignment: .leading, spacing: 2) {
            Text(" ").font(G.mono(28).bold())
            Text(" ").font(.system(size: 12, design: .rounded))
        }
        .hidden().frame(maxWidth: .infinity, alignment: .leading).overlay {
            if settled {
                let values = StatsView.values(feed)
                Drawn { context, _ in Ink.draw(values, contrast: contrast, in: context) }
            } else {
                Layers(feed: feed)
            }
        }
    }

    private struct Layers: NSViewRepresentable {
        let feed: RoundFeed

        func makeNSView(context: Context) -> StatsView { StatsView(feed) }
        func updateNSView(_ view: StatsView, context: Context) { view.contrast = context.environment.colorSchemeContrast }
    }
}

final class StatsView: NSView, RoundFollower {
    private let feed: RoundFeed
    private let text = DrawnView()
    private var values: [String]
    var contrast = ColorSchemeContrast.standard { didSet { if contrast != oldValue { text.needsDisplay = true } } }

    init(_ feed: RoundFeed) {
        self.feed = feed
        values = Self.values(feed)
        super.init(frame: .zero)
        addSubview(text)
        text.paint = { [unowned self] context, _ in Ink.draw(values, contrast: contrast, in: context) }
        feed.add(self)
    }

    required init?(coder: NSCoder) { fatalError("StatsView is created in code") }

    static func values(_ feed: RoundFeed) -> [String] {
        guard let live = feed.session.round.live() else { return ["—", "—"] }
        return ["\(Int(live.wpm.rounded()))", "\(Int((live.accuracy * 100).rounded()))%"]
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func layout() { super.layout(); text.fill(self) }

    func follow(tick: Bool) {
        let values = Self.values(feed)
        if values != self.values { self.values = values; text.needsDisplay = true }
    }

    // Two elements that read as a sentence each.
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? {
        let live = feed.session.round.live()
        let spoken = [live.map { "\(Int($0.wpm.rounded())) palabras por minuto" } ?? "Palabras por minuto: sin datos",
                      live.map { "\(Int(($0.accuracy * 100).rounded())) por ciento de precisión" } ?? "Precisión: sin datos"]
        return zip(Ink.cells(values, scale: window?.backingScaleFactor ?? 1), spoken).map { cell, label in
            let width = max(Ink.width(cell.value, Ink.value), Ink.width(cell.name, Ink.caption))
            let frame = window?.convertToScreen(convert(NSRect(x: cell.x, y: 0, width: width, height: bounds.height), to: nil)) ?? .zero
            return NSAccessibilityElement.element(withRole: .staticText, frame: frame, label: label, parent: self)
        }
    }
}

/// The typed fraction and, from the first keystroke on, the ghost at the recent pace. It fills the 4 pt of the bar.
struct LiveProgress: View {
    @ObservedObject var feed: RoundFeed
    @Environment(\.settled) private var settled
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            Capsule().fill(G.border(contrast))
            if settled {
                GeometryReader { g in
                    Bar(x: 0, width: g.size.width * RoundProgressView.typed(feed), radius: 2, colors: [G.pink, G.neon], glow: G.neon.opacity(0.8))
                }
            } else {
                Layers(feed: feed)
            }
        }
        .frame(height: 4)
    }

    private struct Layers: NSViewRepresentable {
        let feed: RoundFeed

        func makeNSView(context: Context) -> RoundProgressView { RoundProgressView(feed) }
        func updateNSView(_ view: RoundProgressView, context: Context) { view.reduceMotion = context.environment.accessibilityReduceMotion }
    }
}

final class RoundProgressView: NSView, RoundFollower {
    private let feed: RoundFeed
    private let bar = BarView(), ghost = BarView()
    var reduceMotion = false
    private static let gradient = [G.pink, G.neon].map { $0.resolve(in: EnvironmentValues()) }
    private static let glow = G.neon.opacity(0.8).resolve(in: EnvironmentValues())
    private static let white = [G.fg.opacity(0.5).resolve(in: EnvironmentValues())]

    init(_ feed: RoundFeed) {
        self.feed = feed
        super.init(frame: .zero)
        ghost.isHidden = true
        addSubview(bar)
        addSubview(ghost)
        feed.add(self)
    }

    required init?(coder: NSCoder) { fatalError("RoundProgressView is created in code") }

    static func typed(_ feed: RoundFeed) -> Double { feed.target.isEmpty ? 0 : Double(feed.typed.count) / Double(feed.target.count) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        bar.frame = bounds
        ghost.frame = bounds.insetBy(dx: 0, dy: -4)
        place(slide: false, ghost: true)
    }

    func follow(tick: Bool) { place(slide: !reduceMotion, ghost: tick || !feed.running || !feed.session.showsGhost) }

    private func place(slide: Bool, ghost moves: Bool) {
        guard bounds.width > 0 else { return }
        // Radius 2 is half the bar: a capsule.
        bar.show(x: 0, width: bounds.width * Self.typed(feed), radius: 2, colors: Self.gradient, glow: Self.glow, slide: slide ? .easeOut(0.08) : nil)
        guard moves else { return }
        // Placed where it will be at the next tick and moved there linearly, so it is exact at every instant.
        let shown = feed.running ? feed.session.ghost(now: Date().addingTimeInterval(reduceMotion ? 0 : 0.5)) : nil
        if let shown {
            ghost.show(x: (bounds.width - 2) * shown, width: 2, radius: 1, colors: Self.white, glow: nil, slide: slide && !ghost.isHidden ? .linear(0.5) : nil)
        }
        ghost.isHidden = shown == nil
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .progressIndicator }
    override func accessibilityLabel() -> String? { "Progreso" }
    override func accessibilityValue() -> Any? {
        let progress = Self.typed(feed)
        let side = (feed.running ? feed.session.ghost() : nil).map { progress >= $0 ? ", por delante de tu marca" : ", por detrás de tu marca" } ?? ""
        return "\(Int((progress * 100).rounded())) por ciento" + side
    }
}
