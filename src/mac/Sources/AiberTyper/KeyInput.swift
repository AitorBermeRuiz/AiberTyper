import AppKit
import Observation

/// Turns the panel's key events into the round's text the way a text field would, without a text view behind it:
/// dead keys, the accent menu of a key held down and input methods compose, and ⌫, ⌥⌫, ⌘⌫ and ⌃⌫ delete.
/// It holds no typed text of its own: it reads `text` and sends every change to `onChange`, so the round stays the
/// only copy. The caret is always at the end.
final class KeyInput: NSView, NSTextInputClient {
    private let text: () -> String
    private let onChange: (String) -> Void
    /// What a dead key or an input method is still composing. For AppKit it follows the typed text; it reaches the
    /// round only once confirmed, as in the text field this view replaces.
    private var composing = ""

    /// `round` reads what changes when a round starts (the round number): each change ends what is composing.
    init(text: @escaping () -> String, round: @escaping () -> Int = { 0 }, onChange: @escaping (String) -> Void) {
        self.text = text
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        endCompositionOnNewRound(round)
    }

    required init?(coder: NSCoder) { fatalError("KeyInput is created in code") }

    override var acceptsFirstResponder: Bool { true }
    /// Clicks go through to the card behind it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    /// AppKit turns the key into `insertText`, `setMarkedText` or `doCommand(by:)`.
    override func keyDown(with event: NSEvent) { interpretKeyEvents([event]) }

    /// Forgets what is composing: a key the panel handles itself (Tab, Enter, Esc) has ended it.
    func discardComposition() {
        composing = ""
        inputContext?.discardMarkedText()
    }

    /// However a round starts (a key, a click on Otra ronda, the language or a collection, the shortcut), it gets none
    /// of a pending accent.
    private func endCompositionOnNewRound(_ round: @escaping () -> Int) {
        withObservationTracking { _ = round() } onChange: { [weak self] in
            DispatchQueue.main.async { self?.discardComposition(); self?.endCompositionOnNewRound(round) }
        }
    }

    private func type(_ typed: String) {
        onChange(typed)
        NSAccessibility.post(element: self, notification: .valueChanged)
        NSAccessibility.post(element: self, notification: .selectedTextChanged)
    }

    /// The text as AppKit sees it: what is typed, then what is composing. Its ranges count UTF-16 units.
    private var content: NSString { (text() + composing) as NSString }
    private var composingLength: Int { (composing as NSString).length }

    func insertText(_ string: Any, replacementRange: NSRange) {
        let typed = text() as NSString
        // Over the composing text at the end, or where AppKit asks (the accent menu replaces the letter before); the
        // composing text goes either way.
        var target = NSRange(location: typed.length, length: 0)
        if replacementRange.location != NSNotFound, NSMaxRange(replacementRange) <= typed.length + composingLength {
            let start = min(replacementRange.location, typed.length)
            target = NSRange(location: start, length: min(NSMaxRange(replacementRange), typed.length) - start)
        }
        composing = ""
        type(typed.replacingCharacters(in: target, with: Self.plain(string)))
    }

    // shortcut: an input method that reopens typed text (a replacement range here) is not handled, since no round has
    // Chinese, Japanese or Korean text; take that range out of the round when one does.
    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) { composing = Self.plain(string) }

    /// AppKit ends the composition: what was composing is typed as it is.
    func unmarkText() {
        guard !composing.isEmpty else { return }
        let typed = text() + composing
        composing = ""
        type(typed)
    }

    func hasMarkedText() -> Bool { !composing.isEmpty }
    func markedRange() -> NSRange { NSRange(location: composing.isEmpty ? NSNotFound : content.length - composingLength, length: composingLength) }
    func selectedRange() -> NSRange { NSRange(location: content.length, length: 0) }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func characterIndex(for point: NSPoint) -> Int { NSNotFound }

    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        let content = self.content
        let actual = NSIntersectionRange(range, NSRange(location: 0, length: content.length))
        actualRange?.pointee = actual
        return NSAttributedString(string: content.substring(with: actual))
    }

    /// Where the accent menu and an input method's candidates show: at this view.
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        window?.convertToScreen(convert(bounds, to: nil)) ?? .zero
    }

    /// The deletions a text field does with the caret at the end; moves and everything else change nothing.
    override func doCommand(by selector: Selector) {
        let typed = text()
        switch selector {
        case #selector(deleteBackward(_:)): type(String(typed.dropLast()))
        case #selector(deleteBackwardByDecomposingPreviousCharacter(_:)):
            // ⌃⌫ takes the accent off the last letter, or deletes it when it has none.
            let pieces = typed.decomposedStringWithCanonicalMapping.unicodeScalars.dropLast()
            type(String(String.UnicodeScalarView(pieces)).precomposedStringWithCanonicalMapping)
        case #selector(deleteWordBackward(_:)):
            let word = NSAttributedString(string: typed).nextWord(from: (typed as NSString).length, forward: false)
            type((typed as NSString).substring(to: word))
        case #selector(deleteToBeginningOfLine(_:)), #selector(deleteToBeginningOfParagraph(_:)): type("")
        default: break
        }
    }

    private static func plain(_ string: Any) -> String { (string as? NSAttributedString)?.string ?? string as? String ?? "" }

    // VoiceOver reads this view as the text field it replaces.
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .textField }
    override func accessibilityValue() -> Any? { text() }
    override func accessibilityNumberOfCharacters() -> Int { (text() as NSString).length }
    override func accessibilitySelectedTextRange() -> NSRange { NSRange(location: (text() as NSString).length, length: 0) }
}

/// What is typed is what arrives: no suggestions, corrections or replacements.
extension KeyInput: NSTextInputTraits {
    var autocorrectionType: NSTextInputTraitType { get { .no } set {} }
    var spellCheckingType: NSTextInputTraitType { get { .no } set {} }
    var textReplacementType: NSTextInputTraitType { get { .no } set {} }
    var textCompletionType: NSTextInputTraitType { get { .no } set {} }
    var inlinePredictionType: NSTextInputTraitType { get { .no } set {} }
}
