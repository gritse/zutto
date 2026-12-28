//
//  PhoneTerminalView.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import SwiftTerm
internal import SwiftUI
internal import Synchronization
internal import UIKit
internal import ZuttoClient
internal import ZuttoEngine
internal import ZuttoProtocol

/// The terminal view of a tab on the phone: SwiftTerm's view as its own delegate,
/// which hands what it sends to its session's shell (`SessionShell`) and says what
/// only a view knows: its size whenever its grid changes, who has the keyboard, and
/// what it answers by itself, which is no typing.
///
/// Its grid and its session's size change together or not at all. The library
/// gives the terminal the grid of the view's bounds whenever their size changes,
/// and that rewraps lines, cuts rows and moves the cursor, which coming back to the
/// old size does not undo: a program whose session heard of no change draws nothing
/// again. So nothing sets the view's frame but its surface, once its layout stood
/// still, and the session is told the new size in the same turn.
///
/// It has no key row of its own: SwiftTerm's goes. A screen has its own, on the
/// engine's `press` and `type`.
final class PhoneTerminalView: TerminalView, TerminalViewDelegate, SessionTerminal {
    var onInput: (ArraySlice<UInt8>) -> Void = { _ in }
    var onResize: () -> Void = {}
    var onRestyle: () -> Void = {}

    /// The engine refuses and counts what is typed where every attach's typing ends,
    /// so the view has nothing to say of it.
    var refusesTyping = false

    private(set) var windowColors: WindowColors?

    /// Receives what the terminal answers by itself: a report of the focus, an
    /// answer to a program's question.
    var onAnswer: (ArraySlice<UInt8>) -> Void = { _ in }

    /// Called with the columns and rows, once they stand still.
    var onGrid: (_ columns: Int, _ rows: Int) -> Void = { _, _ in }

    /// Called when the view took the keyboard, or lost it.
    var onFocus: (Bool) -> Void = { _ in }

    /// Whether a tap may bring the keyboard now: not to a terminal under a notice that
    /// waits for the person, where nothing can be typed. What else a tap and a hold do
    /// there, open a link and mark text, they go on doing.
    var tapBringsKeyboard: () -> Bool = { true }

    /// Whether it was taken out of its surface and is there only until the keyboard has gone from it
    /// (`SurfaceController.unhost`): unseen, and nobody any more for whoever asks who has the keyboard.
    var isOnItsWayOut = false {
        didSet {
            // Not hidden: UIKit gives the keyboard to another view when the one that has it is.
            alpha = isOnItsWayOut ? 0 : 1
            accessibilityElementsHidden = isOnItsWayOut
        }
    }

    /// Whether text is marked here without a keyboard. The system shows its menu, and asks what
    /// can be copied, only where the first responder is, and a first responder brings a
    /// keyboard: so the view is one with an empty keyboard then. It counts as having none,
    /// for the library as for the engine, until a tap or a screen brings it.
    private var isMarking = false

    override var isFirstResponder: Bool {
        super.isFirstResponder && !isMarking
    }

    /// Whether the library is answering a hold now.
    private var isHeld: Bool {
        gestureRecognizers?.contains { $0 is UILongPressGestureRecognizer && $0.state == .began } == true
    }

    /// Called when the person tapped the terminal and it has the keyboard, to type there: it
    /// took it for the tap, or had it.
    var onTap: () -> Void = {}

    /// The library's recognizer of a single tap.
    private var singleTap: UITapGestureRecognizer? {
        gestureRecognizers?.lazy.compactMap { $0 as? UITapGestureRecognizer }.first { $0.numberOfTapsRequired == 1 }
    }

    /// Called with an `http` or `https` link the person tapped.
    var onLink: (URL) -> Void = { _ in }

    /// Whether `shift` is held for the next key, as SwiftTerm's view holds `ctrl` and
    /// `option` (`heldModifiers`).
    var shiftModifier = false

    /// Called when a key was typed or pressed, with every sequence of it sent: only
    /// then is what was held for it let go, as SwiftTerm uses the modifiers up one
    /// after the other on the way.
    var onKey: () -> Void = {}

    /// Whether a key is on its way through the view (`asOneKey`).
    private(set) var isInAKey = false

    /// Whether what is held is taken off and put back from inside the view, around a
    /// word that is typed as it is, and not used up by a key (`endComposition`).
    var isPuttingHeldAside = false

    /// Whether a change of the grid is told as it comes. It is not while one thing
    /// changes the grid in steps (`changingItsSizeOnce`).
    var tellsEachSize = true

    /// The style and the appearance the view has.
    private var applied: (style: TerminalStyle, isDark: Bool)?

    /// What a paste that is being handed to the terminal has sent so far, or `nil`
    /// while none is. The terminal sends from wherever it is called, under its lock.
    private let pasted = Mutex<[UInt8]?>(nil)

    /// A view in a size, styled, before anything is fed to it. The font is set
    /// before the first layout: one set later queues a size of its own.
    init(size: CGSize, style: TerminalStyle, isDark: Bool) {
        super.init(frame: CGRect(origin: .zero, size: size), font: style.font)

        terminalDelegate = self

        // No key row above the keyboard, and no corrections: a screen has its own
        // keys, and a shell takes what is typed as it is typed.
        inputAccessoryView = nil
        autocorrectionType = .no
        autocapitalizationType = .none
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        spellCheckingType = .no

        // What the element is called; what it says is the library's, the screen's text.
        accessibilityLabel = TabSession.label

        apply(style, isDark: isDark)
        singleTap?.addTarget(self, action: #selector(wasTapped))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not made from a file")
    }

    /// Gives the view a style and an appearance, if it has another: as when the
    /// appearance turns dark, and when the surface's style changed while the view
    /// waited for its paint.
    ///
    /// Colours that stay are not set again, as when the font alone changed: setting
    /// them takes back what a program set for itself, here and, told on, in the
    /// session.
    ///
    /// - Returns: Whether the view has another font now, and so cells of another
    ///   size.
    @discardableResult
    func apply(_ style: TerminalStyle, isDark: Bool) -> Bool {
        guard applied?.style != style || applied?.isDark != isDark else {
            return false
        }

        applied = (style, isDark)

        let palette = isDark ? style.dark : style.light
        let hasAnotherFont = font != style.font

        if hasAnotherFont {
            font = style.font
        }

        let ansi = palette.ansi.map(\.forTheTerminal)
        let cursor = palette.cursor.forTheTerminal

        let colors = WindowColors(
            foreground: WindowColor(palette.text.forTheTerminal),
            background: WindowColor(palette.background.forTheTerminal),
            palette: ansi.count == 16 ? ansi.map(WindowColor.init) : [],
            cursor: WindowColor(cursor)
        )

        let before = windowColors
        let areOtherColors = colors != before

        if areOtherColors {
            if ansi.count == 16 {
                installColors(ansi)
            }

            // The background is the library's to draw, in its layer, under cells it
            // leaves clear: the view's own `backgroundColor` stays as it is, as UIKit
            // takes a view with an opaque one for opaque, and such a view's cells
            // come out black.
            nativeBackgroundColor = UIColor(palette.background)
            nativeForegroundColor = UIColor(palette.text)
            setDefaultCursorColor(cursor)
        }

        selectedTextBackgroundColor = UIColor(palette.selection)
        keyboardAppearance = isDark ? .dark : .light
        updateColorScheme(isDark ? .dark : .light, notify: false)

        guard areOtherColors else {
            return hasAnotherFont
        }

        windowColors = colors
        onRestyle()

        if before != nil {
            notifyColorScheme()
        }

        return hasAnotherFont
    }

    /// What the terminal answers by itself goes its own way, apart from what is
    /// typed. It is called under the terminal's lock, from wherever the view is fed,
    /// and handed on a turn later, as the view hands on what it sends.
    ///
    /// A paste comes this way too, as the terminal writes it, in brackets when the
    /// program asked: it is the person's, and is gathered for whoever hands it over.
    nonisolated override func send(source: Terminal, data: ArraySlice<UInt8>) {
        let bytes = Array(data)

        let isPasted = pasted.withLock { gathered in
            guard gathered != nil else {
                return false
            }

            gathered?.append(contentsOf: bytes)

            return true
        }

        guard !isPasted else {
            return
        }

        Task { @MainActor [weak self] in
            self?.onAnswer(bytes[...])
        }
    }

    /// Pastes text as one paste: what the terminal sends for it reaches the session
    /// as one write, the way everything typed goes, before this returns. A word that
    /// the input system composes in the view is ended first, and typed as far as it
    /// went: the paste and what follows it come after it, not into it.
    func paste(text: String) {
        endComposition(typingIt: true)

        handingOverAPaste {
            pasteText(text)
        }
    }

    /// The system's paste, as from the menu over a selection or a keyboard's ⌘V.
    override func paste(_ sender: Any?) {
        handingOverAPaste {
            super.paste(sender)
        }
    }

    private func handingOverAPaste(_ hand: () -> Void) {
        pasted.withLock { $0 = [] }
        hand()

        let bytes = pasted.withLock { gathered in
            defer {
                gathered = nil
            }

            return gathered ?? []
        }

        if !bytes.isEmpty {
            onInput(bytes[...])
        }
    }

    /// The element says no value. UIKit's own for a view that takes text is what
    /// the input system holds of it, which here is what was typed since the last
    /// Return, in clear, also where the screen shows none of it, as a password. What
    /// is on the screen is read line by line, the library's way.
    ///
    /// Not closed by this: the input system itself is still handed that text, as the
    /// context of its word bar (`text(in:)`), which only the terminal library can
    /// change, as it keeps it for the keyboard's repeat of delete and for composing.
    override var accessibilityValue: String? {
        get {
            nil
        }

        set {}
    }

    /// No word is offered in the text itself as it is typed: a shell's line is no
    /// prose.
    @objc var inlinePredictionType: UITextInlinePredictionType {
        .no
    }

    /// What the system's keyboard types, and a screen's row (`type`). A `shift` that is
    /// held is for a Return above all, which the system's keyboard has no `shift` for: a
    /// new line in a program that tells the two apart. With `ctrl` or `option` held, a
    /// Cyrillic letter is the key it is on (`LatinKey`).
    override func insertText(_ text: String) {
        asOneKey {
            let isWithAKey = !isPuttingHeldAside && (controlModifier || metaModifier)
            let text = isWithAKey ? LatinKey.of(text) ?? text : text

            guard shiftModifier, !isPuttingHeldAside else {
                super.insertText(text)

                return
            }

            shiftModifier = false

            if text == "\n" {
                press(TerminalView.FunctionalKey.enter, modifiers: .shift)
            } else {
                super.insertText(text.uppercased())
            }
        }
    }

    /// Does what one key does, and says that it did once all of it is done, also where
    /// one way into the view leads to another.
    func asOneKey(_ key: () -> Void) {
        guard !isInAKey else {
            key()

            return
        }

        isInAKey = true
        key()
        isInAKey = false
        onKey()
    }

    /// The library may hear of the tap after this: who has the keyboard is asked a turn
    /// later.
    @objc private func wasTapped() {
        Task {
            if isFirstResponder {
                onTap()
            }
        }
    }

    /// The library takes the keyboard from inside its answer to a tap, for which alone the
    /// recognizer has ended. It waits for a second tap before, so that a tap is known here
    /// by nothing sooner. It takes it for a hold, too, to show its menu: that brings no
    /// keyboard where none is up, as the terminal would move away under the finger.
    override func becomeFirstResponder() -> Bool {
        guard isFirstResponder || singleTap?.state != .ended || tapBringsKeyboard() else {
            return false
        }

        if isHeld, !isFirstResponder, isMarking || window?.firstResponderInside == nil {
            return beginMarking()
        }

        let wasMarking = isMarking

        if wasMarking {
            isMarking = false
            inputView = nil
        }

        let took = super.becomeFirstResponder()

        if took {
            if wasMarking {
                reloadInputViews()
            }

            onFocus(true)
        }

        return took
    }

    private func beginMarking() -> Bool {
        isMarking = true
        inputView = UIView()

        guard super.becomeFirstResponder() else {
            endMarking()

            return false
        }

        return true
    }

    private func endMarking() {
        isMarking = false
        inputView = nil
    }

    override func resignFirstResponder() -> Bool {
        let left = super.resignFirstResponder()

        if left, isMarking {
            endMarking()
        } else if left {
            onFocus(false)
        }

        return left
    }

    /// Gives the terminal the grid of the view's own bounds again, after a paint
    /// that ended in another one: a view that was laid out before takes its grid from
    /// its bounds only when their size changes. Nothing of what the program set is
    /// taken back by it, and the session is told the grid when it is another.
    func takeGridOfBounds() {
        fitGridToBounds()
    }

    // MARK: TerminalViewDelegate

    /// The view's terminal has another grid: the session is told in the same turn,
    /// so the two never differ. Whoever gives the view its size has waited for it to
    /// stand still (`SurfaceController`).
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        if tellsEachSize {
            tellSize()
        }
    }

    /// The bell is silent for now: a screen may want it later.
    func bell(source: TerminalView) {}

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onInput(data)
    }

    func setTerminalTitle(source: TerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func scrolled(source: TerminalView, position: Double) {}

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    /// Only `http` and `https` links open, and only as the app's own way of opening
    /// a link has it.
    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        guard let url = URL(string: request.link), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return
        }

        onLink(url)
    }

    /// A program may write the clipboard.
    func clipboardCopy(source: TerminalView, content: Data) {
        UIPasteboard.general.string = String(decoding: content, as: UTF8.self)
    }

    /// And never read it.
    func clipboardRead(source: TerminalView, selection: String) -> Data? {
        nil
    }

    func clipboardRead(source: TerminalView) -> Data? {
        nil
    }
}

extension TerminalStyle {
    /// The font a terminal is drawn in: the one named, when the app has it, else
    /// the system's monospaced.
    var font: UIFont {
        if let fontName, let font = UIFont(name: fontName, size: fontSize) {
            return font
        }

        return UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }
}

extension SwiftUI.Color {
    /// A colour of a style as the terminal takes it, sixteen bits a component.
    var forTheTerminal: SwiftTerm.Color {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0

        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: nil)

        func component(_ value: CGFloat) -> UInt16 {
            UInt16((min(max(value, 0), 1) * 65535).rounded())
        }

        return SwiftTerm.Color(red: component(red), green: component(green), blue: component(blue))
    }
}

#endif
