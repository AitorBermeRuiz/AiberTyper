import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// `--bench`: bench.sh drives this instance through stdin, with a temporary history and settings, never the user's.
let bench = CommandLine.arguments.contains("--bench")
let benchDir = FileManager.default.temporaryDirectory.appendingPathComponent("aiber-bench-\(UUID().uuidString)")

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let session: Session = {
        guard bench else { return Session() }
        UserDefaults.standard.removePersistentDomain(forName: "aiber-bench")
        let defaults = UserDefaults(suiteName: "aiber-bench")!
        defaults.set(true, forKey: "welcomed") // a benchmark run gets no welcome
        defaults.set("", forKey: "rankingName") // and sends no score to the real ranking
        return Session(history: History(url: benchDir.appendingPathComponent("history.json")), folder: benchDir.appendingPathComponent("Colecciones"),
                       defaults: defaults)
    }()
    /// The typing panel, built at the first `show()`: until then the app is its menu bar icon alone, with half the
    /// memory and half the launch work.
    var panel: NSPanel?
    /// Gets the panel's keystrokes and types them into the round (see `KeyInput`).
    private(set) lazy var input = KeyInput(text: { [session] in session.round.typed }, round: { [session] in session.roundNumber },
                                            onChange: { [session] in session.type($0); RoundFeed.current?.update() })
    var statusItem: NSStatusItem!
    var previousApp: NSRunningApplication?
    var practice: NSMenuItem!
    var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        refreshDot()
        watchResult()
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in self?.refreshDot() }
        let menu = NSMenu()
        practice = NSMenuItem(title: "Practicar", action: #selector(show), keyEquivalent: "")
        practice.target = self
        menu.addItem(practice)
        menu.addItem(withTitle: "Ajustes…", action: #selector(showSettings), keyEquivalent: ",").target = self
        apply(HotKey.saved)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, event.window === panel else { return event }
            switch PanelKey(event: event, picking: self.session.picking) {
            case .pass:
                // The key is typed whatever was clicked last: the input gets it.
                if panel.firstResponder !== self.input { panel.makeFirstResponder(self.input) }
                return event
            case .ignore: break
            case .hide: self.hide()
            case .openPicker: self.session.openPicker()
            case .toggleLanguage: self.session.toggleLanguage()
            case .newRound: self.session.newRound()
            case .settings: self.showSettings()
            case .closePicker: self.session.closePicker()
            case .choose: self.session.choosePicked()
            case .delete: self.session.deleteInPicker()
            case .favorite: self.session.toggleFavoritePicked()
            case .importCollections: self.importCollections()
            case .move(let step): self.session.movePicker(step)
            case .filter(let chars): self.session.typeInPicker(chars)
            }
            // A key the panel handles itself ends a pending accent: the round it starts gets none of it.
            self.input.discardComposition()
            return nil
        }
        if bench { readBenchCommands() }
        // First launch opens the panel with the welcome line. A start at login never opens the panel, and a user
        // whose login item is already enabled has found Ajustes and needs no welcome.
        // shortcut: a login item added by hand in System Settings reads as `.notRegistered`, so an empty history
        // there shows the welcome once; detect the launch kind if users report it.
        if session.welcome, SMAppService.mainApp.status != .enabled { show() }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = true
        // The SwiftUI card draws its own rounded background; the theme is dark-only.
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        let host = NSHostingController(rootView: TyperView(session: session, onImport: { [weak self] in self?.importCollections() }, onClose: { [weak self] in self?.hide() },
                                                           onSettings: { [weak self] in self?.showSettings() }))
        host.sizingOptions = [.preferredContentSize]
        // Under the transparent titlebar, safe-area changes on every resize loop the layout and AppKit aborts.
        host.safeAreaRegions = []
        panel.contentViewController = host
        // Sized now, not at the next layout: show() centers it right away.
        panel.setContentSize(host.view.fittingSize)
        // In the card's top-left corner, where the accent menu of a key held down shows.
        host.view.addSubview(input)
        return panel
    }

    /// One command per line: `show`, `hide`, `type <wpm>`. Each answers one line when done; end of input quits.
    func readBenchCommands() {
        setlinebuf(stdout)
        print("ready \(benchDir.path)")
        Thread.detachNewThread {
            while let line = readLine() {
                DispatchQueue.main.async { self.runBench(line.split(separator: " ").map(String.init)) }
            }
            DispatchQueue.main.async {
                // The benchmark's rounds and settings never outlive the run.
                try? FileManager.default.removeItem(at: benchDir)
                UserDefaults.standard.removePersistentDomain(forName: "aiber-bench")
                NSApp.terminate(nil)
            }
        }
    }

    func runBench(_ command: [String]) {
        switch command.first {
        case "show": show(); print("shown")
        case "hide": hide(); print("hidden")
        case "type":
            // Real key events through the app's queue: the key monitor, the key input and session.type, as when typing.
            // One strict timer: with the default leeway macOS delays a timer by up to a tenth of its wait while the
            // app is otherwise idle, and the round would be typed slower than asked.
            let gap = 60 / ((Double(command.last!) ?? 80) * 5)
            var pending = Array(session.round.target)[...]
            let count = pending.count
            let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
            timer.schedule(deadline: .now(), repeating: gap, leeway: .milliseconds(1))
            timer.setEventHandler { [self] in
                guard let c = pending.popFirst() else {
                    timer.cancel()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                        let r = session.result
                        print("typed chars=\(count) wpm=\(Int(r?.wpm ?? 0)) accuracy=\(Int((r?.accuracy ?? 0) * 100)) finished=\(r != nil)")
                    }
                    return
                }
                NSApp.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: panel?.windowNumber ?? 0, context: nil, characters: String(c),
                                                 charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: 0)!, atStart: false)
                // An event posted from a block waits for the run loop's next wake: wake it, as a key from the keyboard does.
                CFRunLoopWakeUp(CFRunLoopGetMain())
            }
            timer.resume()
        default: print("unknown")
        }
    }

    /// Covers every way the panel leaves the screen, including hidesOnDeactivate, which skips hide().
    func windowDidChangeOcclusionState(_ notification: Notification) {
        let visible = panel?.occlusionState.contains(.visible) ?? false
        // The welcome ends on any visible → not-visible change: the panel closed, hidden on deactivate, on another Space
        // or behind a locked screen; the panel floats above normal windows, so in each of them the user has seen it.
        // The transition guard (it was visible) keeps a launch-time notification from ending it before the panel shows.
        if session.visible, !visible { session.endWelcome() }
        session.visible = visible
    }

    /// Settings window with the Ajustes, Colecciones and Historial tabs; created on first use.
    @objc func showSettings() {
        // Not hide(): it hands focus back to the previous app, whose activation lands after ours and buries this window.
        panel?.orderOut(nil)
        session.reloadCollections() // imported files and edits made in the folder show up
        if settings == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = "Ajustes"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(srgbRed: 0x1B / 255, green: 0x11 / 255, blue: 0x13 / 255, alpha: 1)
            window.isReleasedWhenClosed = false
            let host = NSHostingController(rootView: settingsView())
            host.sizingOptions = [.preferredContentSize]
            // Same as the panel: under the transparent titlebar, safe-area changes loop the layout.
            host.safeAreaRegions = []
            window.contentViewController = host
            window.center()
            settings = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    private func settingsView() -> SettingsView {
        SettingsView(session: session, hotKey: HotKey.saved.label,
                     onChangeHotKey: { [weak self] in self?.changeHotKey() },
                     onImport: { [weak self] in self?.importCollections() },
                     onOpenFolder: { [weak self] in self?.openFolder() })
    }

    /// Validates each file before copying it into the folder, so a broken file never lands there.
    @objc func importCollections() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.json]
        open.allowsMultipleSelection = true
        // The floating panel would cover the open panel; bring it back if nothing gets imported.
        let wasVisible = panel?.isVisible ?? false
        // From the settings window, an import stays there instead of opening the panel.
        let fromSettings = settings?.isKeyWindow == true
        panel?.orderOut(nil)
        // Accessory apps are not frontmost; without this the panel opens behind other windows.
        NSApp.activate(ignoringOtherApps: true)
        guard showImportHelp(), open.runModal() == .OK else {
            if wasVisible { panel?.makeKeyAndOrderFront(nil) }
            return
        }
        var imported: String?
        for url in open.urls {
            do {
                imported = try Collection.install(url, into: session.folder)
            } catch {
                let alert = NSAlert()
                alert.messageText = "No se pudo importar \(url.lastPathComponent)"
                alert.informativeText = error.localizedDescription + "\n\nFormato esperado:\n" + Self.formatExample
                alert.runModal()
            }
        }
        session.reloadCollections()
        guard let imported, let collection = session.collections.first(where: { $0.id == imported }) else {
            if wasVisible { panel?.makeKeyAndOrderFront(nil) }
            return
        }
        session.choose(collection)
        fromSettings ? settings?.makeKeyAndOrderFront(nil) : show()
    }

    /// Explains the file format before the first import; false if the user cancels.
    func showImportHelp() -> Bool {
        guard !UserDefaults.standard.bool(forKey: "hideImportHelp") else { return true }
        let alert = NSAlert()
        alert.messageText = "Importar colección"
        alert.informativeText = "Elige un archivo .json con este formato:"
        alert.icon = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 40, weight: .regular))
        alert.accessoryView = importHelpView()
        alert.addButton(withTitle: "Aceptar")
        alert.addButton(withTitle: "Cancelar")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "No volver a mostrar este mensaje nunca más"
        let accepted = alert.runModal() == .alertFirstButtonReturn
        // Only an accepted dialog is remembered, so cancelling never hides the help by accident.
        if accepted, alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: "hideImportHelp") }
        return accepted
    }

    /// The collection file format, shown in the import help and in import errors.
    static let formatExample = """
        {
          "name": "Programación",
          "quotes": [
            { "text": "Una frase.", "source": "Autor" },
            { "text": "Una frase sin fuente." }
          ]
        }
        """

    /// The format example as an indented code block, followed by the field rules.
    private func importHelpView() -> NSView {
        let code = NSTextField(labelWithString: Self.formatExample)
        code.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        code.isSelectable = true
        let box = NSView()
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        box.layer?.cornerRadius = 8
        code.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(code)
        NSLayoutConstraint.activate([
            code.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            code.trailingAnchor.constraint(lessThanOrEqualTo: box.trailingAnchor, constant: -12),
            code.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            code.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
        ])
        let rules = NSTextField(wrappingLabelWithString: """
            • name y text son obligatorios.
            • source es opcional.
            • Se descartan las frases de más de \(Collection.maxChars) caracteres y las que tienen emojis o caracteres anchos (chino, japonés, coreano).
            """)
        rules.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        rules.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [box, rules])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        box.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        stack.frame.size = NSSize(width: 300, height: stack.fittingSize.height)
        stack.widthAnchor.constraint(equalToConstant: 300).isActive = true
        stack.layoutSubtreeIfNeeded()
        stack.frame.size = stack.fittingSize
        return stack
    }

    /// Registers `hotKey` and shows it in the menu; false if another app already owns it.
    @discardableResult
    func apply(_ hotKey: HotKey) -> Bool {
        let ok = registerHotKey(hotKey) { [weak self] in
            guard let self else { return }
            panel?.isKeyWindow == true ? hide() : show()
        }
        practice.title = ok ? "Practicar  \(hotKey.label)" : "Practicar (\(hotKey.label) ocupado)"
        session.setShortcut(hotKey.label, active: ok)
        return ok
    }

    /// Records a new global shortcut: the next key pressed with ⌘, ⌥ or ⌃ while the dialog is open.
    @objc func changeHotKey() {
        let old = HotKey.saved
        var recorded: HotKey?
        let shown = NSTextField(labelWithString: old.label)
        shown.font = .monospacedSystemFont(ofSize: 22, weight: .medium)
        shown.alignment = .center
        shown.frame.size = NSSize(width: 260, height: 32)
        let alert = NSAlert()
        alert.messageText = "Cambiar atajo"
        alert.informativeText = "Pulsa la nueva combinación. Tiene que incluir ⌘, ⌥ o ⌃. No se permiten ⌘+letra (atajos de las apps) ni ⌥ con una tecla que escribe algo, como ⌥+letra o ⌥+signo (acentos y símbolos)."
        alert.icon = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 40, weight: .regular))
        alert.accessoryView = shown
        alert.addButton(withTitle: "Guardar")
        alert.addButton(withTitle: "Cancelar")
        alert.addButton(withTitle: "Restablecer \(HotKey.standard.label)")
        // Free the current shortcut so pressing it again records it instead of opening the panel.
        unregisterHotKey()
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let hotKey = HotKey(event: event) else { return event }
            recorded = hotKey
            shown.stringValue = hotKey.label
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        monitor.map(NSEvent.removeMonitor)
        let chosen = answer == .alertFirstButtonReturn ? recorded ?? old : answer == .alertThirdButtonReturn ? .standard : old
        if apply(chosen) {
            HotKey.saved = chosen
        } else if chosen != old { // a busy old shortcut is already flagged in the menu
            let restored = apply(old)
            let busy = NSAlert()
            busy.messageText = "\(chosen.label) ya lo usa otra app"
            busy.informativeText = restored ? "Se mantiene \(old.label). Prueba otra combinación." : "Ningún atajo activo: \(old.label) también está ocupado."
            busy.runModal()
        }
        (settings?.contentViewController as? NSHostingController<SettingsView>)?.rootView = settingsView()
    }

    @objc func openFolder() {
        try? FileManager.default.createDirectory(at: session.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(session.folder)
    }

    @objc func show() {
        let front = NSWorkspace.shared.frontmostApplication
        if front != .current { previousApp = front }
        session.closePicker()
        session.newRound()
        NSApp.activate(ignoringOtherApps: true)
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
        panel.center()
        panel.makeFirstResponder(input)
    }

    /// The menu bar icon carries a reminder dot while today has no round yet.
    func refreshDot() {
        let dot = session.roundsToday() == 0
        statusItem.button?.image = Self.menuBarIcon(dot: dot)
        statusItem.button?.setAccessibilityLabel(dot ? "Aiber Typer: hoy todavía no has practicado" : "Aiber Typer")
    }

    /// Refreshes the dot when a round ends; Observation fires once per registration, so it re-arms itself.
    func watchResult() {
        withObservationTracking { _ = session.result } onChange: { [weak self] in
            DispatchQueue.main.async { self?.refreshDot(); self?.watchResult() }
        }
    }

    /// Official Aiber Logo 1B drawn as a monochrome template image for the macOS menu bar; `dot` adds the reminder dot
    /// inside the logo square, so the image stays a template of the same width.
    private static func menuBarIcon(dot: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { rect in
            let w = rect.width, h = rect.height, s = min(w, h)
            let stroke = s * 0.135
            NSColor.black.set()
            let chevron = NSBezierPath()
            chevron.lineWidth = stroke
            chevron.lineCapStyle = .round
            chevron.lineJoinStyle = .round
            chevron.move(to: NSPoint(x: w * 0.18, y: h * 0.77))
            chevron.line(to: NSPoint(x: w * 0.48, y: h * 0.21))
            chevron.line(to: NSPoint(x: w * 0.65, y: h * 0.53))
            chevron.stroke()
            let barY = h * 0.77 + stroke * 0.5 - stroke
            let cursor = NSRect(x: w * 0.56, y: barY, width: w * 0.30, height: stroke)
            NSBezierPath(roundedRect: cursor, xRadius: stroke * 0.48, yRadius: stroke * 0.48).fill()
            if dot {
                let r = s * 0.11
                NSBezierPath(ovalIn: NSRect(x: w * 0.86 - r, y: h * 0.2 - r, width: 2 * r, height: 2 * r)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "AiberTyper"
        return image
    }

    func hide() {
        panel?.orderOut(nil) // windowDidChangeOcclusionState ends the welcome
        previousApp?.activate()
    }

    /// Quitting with ⌘Q must not bring the welcome back on the next launch.
    func applicationWillTerminate(_ notification: Notification) {
        session.endWelcome()
    }
}

let app = NSApplication.shared
// Before AppDelegate creates the Session, which reads these settings.
// A benchmark run never writes the user's settings.
if !bench { migrateDefaults(from: UserDefaults(suiteName: "com.aitor.AitorTyper")) }
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
