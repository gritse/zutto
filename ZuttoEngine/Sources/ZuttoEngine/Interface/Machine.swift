//
//  Machine.swift
//  ZuttoEngine
//

public import Observation

/// A machine the person added, and what is known of it. One object for one id in the
/// whole run; one that was removed keeps its last values and changes no more.
@MainActor @Observable
public final class Machine: Identifiable {
    /// Made on this phone, once; it stays through every edit.
    public nonisolated let id: ID

    public internal(set) var name: String
    public internal(set) var host: String
    public internal(set) var port: Int
    public internal(set) var user: String
    public internal(set) var system: MachineSystem

    /// Where it stands with the machine: one value, for a header.
    public internal(set) var standing: Standing

    /// The host key that is trusted.
    public internal(set) var hostKey: HostKey?

    /// The key it shows and nobody trusted yet: show it, and hand it to `trust(_:)`.
    public internal(set) var hostKeyQuestion: HostKeyQuestion?

    /// Another key than the trusted one, which it shows now. Nothing trusts it; a
    /// machine that was set up anew is removed and added.
    public internal(set) var changedHostKey: HostKey?

    /// What is at the top level, in the Mac's order. `nil` until it was ever known: "nothing yet" is not "empty". It
    /// stays while the machine is not reached, and changes when something comes, goes or moves, never for a dot or
    /// a title.
    public internal(set) var items: [ListItem]?

    /// Whether `items` is the list this phone kept of an earlier run, which may be long out of date: it is shown until
    /// the machine tells its list, the first time in each run. Its tabs show no signal, nothing of it can be changed,
    /// and the store's sums have none of it.
    public internal(set) var isListFromBefore: Bool

    /// Every workspace, folders opened out, in the list's order: to count them, and for a list to choose one from.
    public internal(set) var workspaces: [Workspace]?

    /// The tabs there, and how many show which signal.
    public internal(set) var counts: TabCounts

    /// Whether a change can be asked of it now: it is connected, with the app in front. It is false for a moment
    /// after each return to the app. A change asked meanwhile is not sent, and is a failed change (`.notConnected`).
    public internal(set) var takesChanges: Bool

    /// The first machine listed before this one that is the same machine under another name, as by another
    /// address: found by the list its Zutto keeps, which is one and the same. It says so whichever of the names is
    /// reached now. Each shows that list, with objects of its own, and the store's `counts` and `tabsWithNews`
    /// have it once, under the first of the names that counts there.
    ///
    /// Two machines that were cloned from one disk after Zutto ran on it keep lists with one id too, and are taken
    /// for one machine: the second says so here, and is counted only while the first is not. Nothing here tells
    /// them apart.
    public internal(set) var sameAs: Machine.ID?

    /// The version of Zutto there, once it said it: `nil` before it ever answered, and for one that says none.
    public internal(set) var agentVersion: String?

    /// Sessions there end when the person logs out of the machine, which this phone does at every leaving: worth a
    /// warning. Zutto there says so when it answers; `false` before.
    public internal(set) var endsAtLogout: Bool

    /// Its connection as the engine's test app shows it. No screen of an app reads
    /// it.
    var connectionShown: ConnectionShown

    init(id: ID, showing shown: MachineShown) {
        self.id = id
        name = shown.name
        host = shown.host
        port = shown.port
        user = shown.user
        system = shown.system
        standing = shown.standing
        hostKey = shown.hostKey
        hostKeyQuestion = shown.hostKeyQuestion
        changedHostKey = shown.changedHostKey
        items = nil
        workspaces = nil
        counts = shown.list?.counts ?? TabCounts(tabs: 0)
        takesChanges = shown.takesChanges
        isListFromBefore = shown.isListFromBefore
        sameAs = shown.sameAs
        agentVersion = shown.agentVersion
        endsAtLogout = shown.endsAtLogout
        connectionShown = shown.connection
    }
}
