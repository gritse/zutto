//
//  CatalogState.swift
//  Zutto
//

/// The part of the window's state that mirrors the catalogs of Zutto Agent: one for
/// each machine whose workspaces come from one. A machine that is not in it keeps its
/// workspaces in the window's layout, as before.
public nonisolated struct CatalogState: Equatable, Sendable {
    public var machines: [CatalogMachine: MachineCatalog]

    /// What the windows of the app say they are in their `hello` (`WireHello.zutto`),
    /// which an agent then says shows a session (`windows`): whoever makes the state
    /// says it, and a session shown under another id is shown elsewhere.
    let zutto: String

    /// The longest an agent that is not reached waits for its next try, which the
    /// waits grow to (`CatalogRetry`): the app's to say, as it knows whether anybody
    /// waits for the machine. Two minutes for an app that says nothing, a window
    /// that runs on in the background; an app that connects only while a person
    /// looks at it says less.
    let longestWait: Duration

    /// How many tries of an agent that is not reached wait no longer than two seconds
    /// after this Mac woke (`CatalogRetry.longestAfterWake`), as its network can take
    /// a while to be back: none for an app that says nothing.
    let quickTriesAfterWake: Int

    public init(
        machines: [CatalogMachine: MachineCatalog] = [:],
        zutto: String,
        longestWait: Duration = .seconds(120),
        quickTriesAfterWake: Int = 0
    ) {
        self.machines = machines
        self.zutto = zutto
        self.longestWait = longestWait
        self.quickTriesAfterWake = quickTriesAfterWake
    }
}
