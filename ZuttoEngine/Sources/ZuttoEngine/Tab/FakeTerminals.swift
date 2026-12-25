//
//  FakeTerminals.swift
//  ZuttoEngine
//

/// Stands in for the terminal's library in tests: it makes no view, and records
/// what the engine asked of each attach's shell. A test says what a session and a
/// view would: that the view was painted, that the session is lost, what was typed.
final class FakeTerminals: TerminalShowing {
    /// The shells that were made, in order.
    private(set) var shells: [FakeTabShell] = []

    init() {}

    func shell(for session: TabSession) -> any TabShelling {
        let shell = FakeTabShell(session: session)

        shells.append(shell)

        return shell
    }

    /// The shell of an attach, by its number.
    func shell(ofAttach number: Int) -> FakeTabShell? {
        shells.first { $0.session.number == number }
    }
}

/// One attach's shell, played.
final class FakeTabShell: TabShelling {
    /// One thing the shell was asked.
    enum Call: Equatable, Sendable {
        case attach(surface: Int)
        case place(surface: Int)
        case letGo
        case discard
        case press(TerminalInput, KeyModifiers)
        case type(String)
        case paste(String)
        case focus(Bool)
    }

    let session: TabSession

    /// Everything the shell was asked, in order.
    private(set) var calls: [Call] = []

    var onPainted: () -> Void = {}
    var onLost: () -> Void = {}
    var onShellEnded: () -> Void = {}
    var onGrid: (TerminalGrid) -> Void = { _ in }
    var onFocus: (Bool, Bool) -> Void = { _, _ in }
    var onControlUsed: () -> Void = {}
    var holdsControl = false

    /// Whether something else on the played screen has the keyboard, as a text
    /// field the person tapped.
    var isKeyboardElsewhere = false

    /// Whether a program has the whole screen in the played view: a page key is
    /// sent to it, and scrolls the view otherwise.
    var isOnAlternateScreen = false

    init(session: TabSession) {
        self.session = session
    }

    func attach(for surface: Int) {
        calls.append(.attach(surface: surface))
    }

    func place(in surface: Int) {
        calls.append(.place(surface: surface))
    }

    func letGo() {
        calls.append(.letGo)
        session.close()
    }

    func discard() {
        calls.append(.discard)
    }

    /// A key reaches the session as one write, as a view sends it. A page key alone
    /// scrolls the view of a shell's own screen, and writes nothing.
    func press(_ key: TerminalInput, with modifiers: KeyModifiers) {
        calls.append(.press(key, modifiers))

        if key == .pageUp || key == .pageDown, modifiers.isEmpty, !holdsControl, !isOnAlternateScreen {
            return
        }

        session.write(Array("<\(key)>".utf8)[...])

        if holdsControl {
            holdsControl = false
            onControlUsed()
        }
    }

    func type(_ text: String) {
        calls.append(.type(text))
        session.write(Array(text.utf8)[...])

        if holdsControl {
            holdsControl = false
            onControlUsed()
        }
    }

    func paste(_ text: String) {
        calls.append(.paste(text))
        session.write(Array(text.utf8)[...])
    }

    /// The keyboard is given where nothing else has it. A field that has it keeps
    /// it, and the wish went with it, as the view says by losing the keyboard.
    func restoreFocus() {
        calls.append(.focus(true))
        onFocus(!isKeyboardElsewhere, true)
    }

    func focus(_ wanted: Bool) {
        calls.append(.focus(wanted))
        onFocus(wanted, true)
    }

    /// A key that was typed into this shell's view used `ctrl` up.
    func useControl() {
        holdsControl = false
        onControlUsed()
    }

    /// The person types on the system's keyboard, into this shell's view.
    func typeOnTheKeyboard(_ text: String) {
        session.write(Array(text.utf8)[...])
    }
}
