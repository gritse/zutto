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
    /// so that it proves itself or is given up, and the answer waits for that: a
    /// link that does not prove itself, or that the app left meanwhile, is `false`
    /// at once; of one that does, the machine's word is waited for once more, as
    /// long again. So the answer comes within twice this time and the proof's, and
    /// a machine that only stood still for a moment puts nothing in doubt.
    func endedInOrder(attach: Int, within time: Duration) async -> Bool

    /// The attach is over: nothing is kept of it.
    func forget(attach: Int)
}
