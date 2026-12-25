//
//  TabClientMaking.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Makes the client of one attach: what speaks the session protocol to a tab's
/// session on its machine. Each attach has a client of its own, on an asker of its
/// own, and neither is kept for the next.
protocol TabClientMaking: AnyObject {
    /// A client that is there at once and connects by itself. One whose machine has
    /// no connection to ask is lost at once, as any that did not reach its machine.
    func client(for attach: TabAttach) -> any ShellRelaying

    /// Whether the program that carried an attach's connection on its machine ended
    /// the ordinary way after the close, once the machine said how: it came to the
    /// end of what it was sent and passed it on to the session. `false` when the
    /// machine did not say so in time, or the attach is not known.
    ///
    /// It is the best word there is, and no proof that the program in the session
    /// read what was typed: the same is said when the session's side ended first,
    /// and when what was passed on did not leave within the program's own limit.
    ///
    /// When the machine said nothing in time, the attach's link is put in doubt,
    /// so that it proves itself or is given up.
    func endedInOrder(attach: Int, within time: Duration) async -> Bool

    /// The attach is over: nothing is kept of it.
    func forget(attach: Int)
}
