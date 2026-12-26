import AppKit
import SwiftUI

private struct SettledKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// The README renders: every one-shot animation is drawn at its end (see `PlayOnAppear`) and nothing needs AppKit
    /// to draw it (see `Bar`).
    var settled: Bool {
        get { self[SettledKey.self] }
        set { self[SettledKey.self] = newValue }
    }
}

/// How a `Bar` gets to a new place.
struct BarSlide: Equatable {
    var seconds: Double
    var eased: Bool
    static func easeOut(_ seconds: Double) -> BarSlide { BarSlide(seconds: seconds, eased: true) }
    static func linear(_ seconds: Double) -> BarSlide { BarSlide(seconds: seconds, eased: false) }
}

/// A rounded bar `width` wide at `x` of its frame and as tall as it: one color, or two as a leading-to-trailing
/// gradient, with an optional glow. The caret, the progress fill and the ghost are bars.
/// Core Animation draws it and slides it to each new place in the window server, so a slide costs the app no frames:
/// a SwiftUI animation redraws the card on every frame of it, twice as many on a 120 Hz screen.
/// The README renders cannot draw AppKit views: with `settled` the bar is the SwiftUI shape the layers copy.
struct Bar: View {
    var x: CGFloat
    var width: CGFloat
    var radius: CGFloat
    var colors: [Color]
    var glow: Color? = nil
    var slide: BarSlide? = nil
    @Environment(\.settled) private var settled

    var body: some View {
        if settled {
            let gradient = LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            let shape = RoundedRectangle(cornerRadius: radius)
                .fill(colors.count > 1 ? AnyShapeStyle(gradient) : AnyShapeStyle(colors[0]))
                .frame(width: width)
            Group {
                if let glow { shape.shadow(color: glow, radius: BarView.glowRadius) } else { shape }
            }
            .offset(x: x)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            BarLayers(bar: self)
        }
    }
}

private struct BarLayers: NSViewRepresentable {
    let bar: Bar

    func makeNSView(context: Context) -> BarView { BarView() }

    func updateNSView(_ view: BarView, context: Context) {
        let environment = context.environment
        view.show(x: bar.x, width: bar.width, radius: bar.radius, colors: bar.colors.map { $0.resolve(in: environment) },
                  glow: bar.glow?.resolve(in: environment), slide: bar.slide)
    }
}

/// The layers of a `Bar`: the ones SwiftUI makes for the same shape, so the bar looks the same.
final class BarView: NSView {
    static let glowRadius: CGFloat = 6

    /// No implicit animations. Not `setDisableActions` in a transaction of our own: outside of AppKit's, each one is sent to
    /// the window server by itself, several per keystroke.
    private static let still: [String: CAAction] = Dictionary(uniqueKeysWithValues: [
        "position", "bounds", "hidden", "contentsScale", "cornerRadius", "backgroundColor", "colors",
        "shadowColor", "shadowOpacity", "shadowRadius", "shadowOffset", "shadowPath",
    ].map { ($0, NSNull()) })

    /// Carries the color or the glow; `gradient` fills it when there are two colors.
    private let bar = CALayer()
    private let gradient = CAGradientLayer()
    private var x = CGFloat.zero, width = CGFloat.zero, radius = CGFloat.zero
    private var colors: [Color.Resolved] = [], glow: Color.Resolved?
    /// False until the bar has a place: the first one is not a slide.
    private var placed = false

    init() {
        super.init(frame: .zero)
        // A layer of our own, set before `wantsLayer`: AppKit leaves the sublayers of a hosted layer alone.
        layer = CALayer()
        wantsLayer = true
        for layer in [bar, gradient] {
            layer.anchorPoint = .zero
            layer.cornerCurve = .continuous
            layer.allowsEdgeAntialiasing = true
            layer.actions = Self.still
        }
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        bar.addSublayer(gradient)
        layer?.addSublayer(bar)
    }

    required init?(coder: NSCoder) { fatalError("BarView is created in code") }

    /// Clicks go through to the card, as they do through a SwiftUI shape.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        place(slide: nil)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true // another screen has another pixel grid
    }

    func show(x: CGFloat, width: CGFloat, radius: CGFloat, colors: [Color.Resolved], glow: Color.Resolved?, slide: BarSlide?) {
        (self.x, self.width, self.radius) = (x, width, radius)
        if colors != self.colors || glow != self.glow { (self.colors, self.glow) = (colors, glow); paint() }
        place(slide: slide)
    }

    private func paint() {
        if let first = colors.first, let last = colors.last, colors.count > 1 {
            // SwiftUI blends gradients in a perceptual space; eight straight segments follow that curve within a level of color.
            gradient.colors = (0...8).map { first.perceptualMix(last, Float($0) / 8).cgColor }
            bar.backgroundColor = nil
        } else {
            bar.backgroundColor = colors.first?.cgColor
        }
        gradient.isHidden = colors.count < 2
        bar.shadowColor = glow?.cgColor
        bar.shadowOpacity = glow == nil ? 0 : 1
        bar.shadowRadius = Self.glowRadius
        bar.shadowOffset = .zero
    }

    private func place(slide: BarSlide?) {
        guard let window, bounds.height > 0 else { return }
        // Each edge on the nearest pixel of the window, where SwiftUI puts the edges of its own layers.
        let origin = convert(CGPoint.zero, to: nil).x, scale = window.backingScaleFactor
        let snap = { (edge: CGFloat) in ((origin + edge) * scale).rounded() / scale - origin }
        let frame = CGRect(x: snap(x), y: 0, width: snap(x + width) - snap(x), height: bounds.height)
        let old = bar.frame, outline = bar.shadowPath
        bar.frame = frame
        bar.contentsScale = scale
        gradient.frame = bar.bounds
        bar.cornerRadius = min(radius, frame.width / 2, frame.height / 2)
        gradient.cornerRadius = bar.cornerRadius
        // The glow comes from the outline, as SwiftUI's does, not from what the layer draws.
        bar.shadowPath = CGPath(roundedRect: bar.bounds, cornerWidth: bar.cornerRadius, cornerHeight: bar.cornerRadius, transform: nil)
        defer { placed = true }
        guard placed, let slide, old != frame else { return }
        let timing = CAMediaTimingFunction(name: slide.eased ? .easeOut : .linear)
        // Added to the new place and fading to zero, so slides that overlap add up as SwiftUI's do.
        func animate(_ layer: CALayer, _ keyPath: String, from delta: CGFloat) {
            guard delta != 0 else { return }
            let animation = CABasicAnimation(keyPath: keyPath)
            animation.fromValue = delta
            animation.toValue = 0
            animation.isAdditive = true
            // From its start time: without it, a frame drawn before the start shows the bar already at its end.
            animation.fillMode = .backwards
            animation.duration = slide.seconds
            animation.timingFunction = timing
            layer.add(animation, forKey: nil)
        }
        animate(bar, "position.x", from: old.minX - frame.minX)
        for layer in [bar, gradient] { animate(layer, "bounds.size.width", from: old.width - frame.width) }
        if bar.shadowOpacity > 0, let outline {
            // A path cannot be added to another: the glow goes on from where it is now.
            let glow = CABasicAnimation(keyPath: "shadowPath")
            glow.fromValue = bar.presentation()?.shadowPath ?? outline
            glow.duration = slide.seconds
            glow.fillMode = .backwards
            glow.timingFunction = timing
            bar.add(glow, forKey: "glow")
        }
    }
}

extension Color.Resolved {
    /// The color `t` of the way to `other` (0 to 1) in Oklab, the perceptual space SwiftUI blends gradients in.
    func perceptualMix(_ other: Color.Resolved, _ t: Float) -> Color.Resolved {
        func lab(_ c: Color.Resolved) -> (Float, Float, Float) {
            let l = cbrt(0.4122214708 * c.linearRed + 0.5363325363 * c.linearGreen + 0.0514459929 * c.linearBlue)
            let m = cbrt(0.2119034982 * c.linearRed + 0.6806995451 * c.linearGreen + 0.1073969566 * c.linearBlue)
            let s = cbrt(0.0883024619 * c.linearRed + 0.2817188376 * c.linearGreen + 0.6299787005 * c.linearBlue)
            return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
        }
        let a = lab(self), b = lab(other)
        let (L, A, B) = (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
        let l = pow(L + 0.3963377774 * A + 0.2158037573 * B, 3), m = pow(L - 0.1055613458 * A - 0.0638541728 * B, 3)
        let s = pow(L - 0.0894841775 * A - 1.2914855480 * B, 3)
        return Color.Resolved(colorSpace: .sRGBLinear, red: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                              green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                              blue: -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s, opacity: opacity + (other.opacity - opacity) * t)
    }
}
