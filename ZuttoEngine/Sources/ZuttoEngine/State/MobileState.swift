//
//  MobileState.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Everything the engine knows, as values. A screen never reads it: what a screen
/// reads is in the store's objects, which `Showing` writes from it.
nonisolated struct MobileState: Equatable, Sendable {
    var machines = MachinesState()
    var connections = ConnectionsState()

    /// What the machines' agents told, and where the engine is with each: the shared
    /// library's part, which only its reducer changes (`catalogReduce`), but for a
    /// machine that comes or goes, as on the Mac. A machine is named in it by its id.
    ///
    /// `nil` until the keychain said what this run of the app is called to the
    /// sessions (`MachineChanges.zutto`), which the part is made with. No agent is
    /// followed before.
    var catalog: CatalogState?

    /// The folder each session's shell was last said to be in by what its machine's
    /// agent tells of what runs there, by machine and by session. An agent that
    /// cannot say where a shell is leaves the folder out, and the shared library's
    /// part keeps only what was told last: the tab goes on showing the last folder,
    /// as the Mac's window does. Forgotten with the session, and with what was known
    /// of the machine.
    var directories: [Machine.ID: [String: String]] = [:]

    /// The sessions in which a machine saw Claude Code in front, for as long as its status is there
    /// (`isClaudeCodeGone`).
    var fronted: [Machine.ID: Set<String>] = [:]

    /// What this phone keeps of each machine's list between two runs. It is shown only
    /// until the machine's agent told its list in this run.
    var savedLists: [Machine.ID: SavedList] = [:]

    /// The one open tab, and the surfaces in sight.
    var tab = TabState()

    /// What the person asked of the machines' agents and is not settled, and what
    /// of it failed.
    var changes = ChangesState()

    /// What tells this phone of its machines while the app is not running.
    var push = PushState()

    /// Whether the lists are held as they are, as a screen asks while a row is
    /// dragged: nothing comes, goes or moves in them, and everything else is taken
    /// and shown as ever. Let go when the person changes something themselves, when
    /// the app is left, and when it becomes active again.
    var holdsLists = false

    /// What this run of the app is called to the sessions, once the keychain said
    /// it: what the shared library's part was made with, and what each attach says.
    var zutto: String?

    /// The outcome the person saw of each session's program, by catalog and by
    /// session: what the program finished at or failed with when the tab's terminal
    /// was shown, and when that began. Its dot is quiet while its program still says
    /// the same outcome of the same moment. By the catalog and not by the machine in
    /// the list, as one machine can be listed under two names (`seenKey`). In
    /// memory: after a launch a finished tab is news again.
    var seen: [String: [String: SeenOutcome]] = [:]

    /// Whether the app is there. Until it was in front, and while it is left, nothing
    /// is asked of a machine.
    var presence = Presence.notYet

    /// What the time the system gave the app that was left is still held for: the
    /// links to close, and then the machines' answers of how the programs of
    /// attaches ended. It is given back behind both, or when the system ends it.
    var timeHeldFor = BackgroundTimeHold.nothing
}
