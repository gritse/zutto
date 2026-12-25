//
//  HeadlessTerminals.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// Shows the open tab's sessions without a view, for a test on a Mac that speaks to
/// a real session: each attach's shell asks the session for its paint, reads what the
/// session prints and gives it back, as a view's shell does, and keeps it all as
/// text for the test to read.
@MainActor
final class HeadlessTerminals: TerminalShowing {
    /// The size a fresh "view" has, which the session is told before its paint.
    var size = TerminalSize(cols: 57, rows: 19, cellWidth: 8, cellHeight: 17)

    /// The shells that were made, in order.
    private(set) var shells: [HeadlessShell] = []

    func shell(for session: TabSession) -> any TabShelling {
        let shell = HeadlessShell(session: session, size: size)

        shells.append(shell)

        return shell
    }

    /// The shell that was made last.
    var newest: HeadlessShell? {
        shells.last
    }
}

/// One attach's shell without a view.
@MainActor
final class HeadlessShell: TabShelling {
    var onPainted: () -> Void = {}
    var onLost: () -> Void = {}
    var onShellEnded: () -> Void = {}
    var onGrid: (TerminalGrid) -> Void = { _ in }
    var onFocus: (Bool, Bool) -> Void = { _, _ in }
    var onControlUsed: () -> Void = {}
    var holdsControl = false

    let session: TabSession

    /// Everything the session printed since the attach, its paint first.
    private(set) var printed = ""

    /// The paints the session handed over.
    private(set) var paints: [RelayPaint] = []

    private(set) var isPlaced = false
    private(set) var isDiscarded = false

    private var size: TerminalSize
    private var reading: Task<Void, Never>?

    init(session: TabSession, size: TerminalSize) {
        self.session = session
        self.size = size
    }

    /// The size first, then the paint, as a view that was laid out off the screen.
    func attach(for surface: Int) {
        session.resize(to: size)
        session.attach()

        reading = Task { [weak self, session, outputs = session.outputs] in
            for await output in outputs {
                switch output {
                case .painted(let paint):
                    self?.paints.append(paint)
                    self?.printed += paint.steps.map { String(decoding: $0.bytes, as: UTF8.self) }.joined()
                    self?.onPainted()

                case .shellPrinted(let bytes, let read):
                    self?.printed += String(decoding: bytes, as: UTF8.self)
                    session.giveBack(read)

                case .appPrinted(let bytes):
                    self?.printed += String(decoding: bytes, as: UTF8.self)

                case .shellExited:
                    self?.onShellEnded()

                default:
                    break
                }
            }

            if session.loss != nil {
                self?.onLost()
            }
        }
    }

    func place(in surface: Int) {
        isPlaced = true
        onGrid(TerminalGrid(columns: size.cols, rows: size.rows))
    }

    func letGo() {
        session.close()
    }

    func discard() {
        isDiscarded = true
    }

    /// The view's bounds changed, as by a rotation or the keyboard.
    func resize(columns: Int, rows: Int) {
        size = TerminalSize(cols: columns, rows: rows, cellWidth: size.cellWidth, cellHeight: size.cellHeight)
        session.resize(to: size)
        onGrid(TerminalGrid(columns: columns, rows: rows))
    }

    func press(_ key: TerminalInput, with modifiers: KeyModifiers) {
        let bytes: [UInt8]

        switch key {
        case .enter: bytes = [13]
        case .escape: bytes = [27]
        case .tab: bytes = [9]
        case .backspace: bytes = [127]
        case .character(let character):
            let code = character.asciiValue ?? 0

            bytes = modifiers.contains(.control) || holdsControl ? [code & 0x1F] : Array(String(character).utf8)

        case .delete, .up, .down, .left, .right, .home, .end, .pageUp, .pageDown:
            bytes = []
        }

        if holdsControl {
            holdsControl = false
            onControlUsed()
        }

        session.write(bytes[...])
    }

    func type(_ text: String) {
        session.write(Array(text.utf8)[...])
    }

    func paste(_ text: String) {
        session.write(Array(text.utf8)[...])
    }

    func focus(_ wanted: Bool) {
        onFocus(wanted, true)
    }

    func restoreFocus() {
        onFocus(true, false)
    }
}
#endif
