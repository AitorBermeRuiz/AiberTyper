// Temporary: the least an app like this can cost. POC=bar (status item), layers (panel of CALayers), text (panel drawing with Core Text), swiftui.
import AppKit
import SwiftUI

let mode = ProcessInfo.processInfo.environment["POC"] ?? "bar"
let words = "la vida es muy corta y ansiosa para quienes olvidan el pasado, "
let mono = NSFont.monospacedSystemFont(ofSize: 23, weight: .regular)
final class Card: NSView {
    var typed = 0
    override var isFlipped: Bool { true }
    override func draw(_ dirty: NSRect) {
        NSColor(srgbRed: 0.1, green: 0.07, blue: 0.075, alpha: 1).setFill()
        dirty.fill()
        for i in 0..<5 {
            let y = CGFloat(80 + i * 36)
            guard dirty.intersects(NSRect(x: 0, y: y, width: 640, height: 34)) else { continue }
            let s = NSMutableAttributedString(string: String(words.prefix(42)), attributes: [.font: mono, .foregroundColor: NSColor.gray])
            if i == 1 { s.addAttribute(.foregroundColor, value: NSColor.white, range: NSRange(location: 0, length: min(42, typed % 42))) }
            s.draw(at: NSPoint(x: 28, y: y))
        }
        for i in 0..<8 where dirty.maxY > 330 {
            ("Otra ronda" as NSString).draw(at: NSPoint(x: 28 + i * 70, y: 340), withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white])
        }
    }
}
final class D: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!, panel: NSPanel!, card: Card!
    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "A"
        setlinebuf(stdout)
        print("ready")
        Thread.detachNewThread {
            while let l = readLine() { DispatchQueue.main.async { self.run(l) } }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
    func run(_ l: String) {
        if l == "show" {
            if mode != "bar" {
                panel = NSPanel(contentRect: NSRect(x: 200, y: 200, width: 640, height: 380), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
                panel.titlebarAppearsTransparent = true
                panel.titleVisibility = .hidden
                panel.isOpaque = false
                panel.backgroundColor = .clear
                panel.level = .floating
                if mode == "swiftui" {
                    panel.contentViewController = NSHostingController(rootView: SwiftUI.Text(words).frame(width: 640, height: 380))
                } else {
                    card = Card(frame: NSRect(x: 0, y: 0, width: 640, height: 380))
                    if mode == "text" { card.wantsLayer = true }
                    panel.contentView = card
                }
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            }
            print("shown")
        } else {
            var left = 100
            Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { t in
                self.card?.typed += 1
                self.card?.setNeedsDisplay(NSRect(x: 0, y: 116, width: 640, height: 34))
                left -= 1
                if left == 0 { t.invalidate(); print("typed chars=100") }
            }
        }
    }
}
let app = NSApplication.shared
let d = D()
app.delegate = d
app.setActivationPolicy(.accessory)
app.run()
