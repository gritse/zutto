//
//  WindowRequest.swift
//  Hangar
//

/// What a window tells the session of a tab, as a value: each call the window's side
/// makes on the session side (`ShellRelaying`, declared with the window), and the
/// `hello` that comes before all of them. `WindowRequest+Frames.swift` says how each
/// travels.
public nonisolated enum WindowRequest: Equatable, Sendable {
    /// What the window's side speaks. The first thing it sends.
    case hello(WireHello)

    /// Starts the shell, on a pty of the size last told.
    case start(ShellStart)

    /// Bytes for the shell: what is typed and pasted, what the mouse does, and the
    /// answers of the window's terminal.
    case write([UInt8])

    /// The window's terminal has this size now.
    case resize(TerminalSize)

    /// The window's terminal was styled, with these colors.
    ///
    /// - Parameter ifChanged: Whether the session takes them only when they are other
    ///   ones than it was last told. A window that connects to a session that was
    ///   running without it asks so: it cannot know what the session was styled with,
    ///   and telling the same colors again would take back what a program set.
    case restyle(WindowColors, ifChanged: Bool = false)

    /// A terminal of the window's, fresh or reset, is to show the tab from here on.
    case attach

    /// The tab has no terminal in the window from here on.
    case detach

    /// Bytes the app itself has for the terminal, which the shell did not print.
    case show([UInt8])

    /// Drops what a program reported about itself.
    case clearProgramStatus

    /// The window has shown this many bytes of what the shell printed.
    case giveBack(Int)

    /// Ends the shell and what runs in it.
    case terminate

    /// The window lets go of the session. The last thing it sends.
    case close
}
