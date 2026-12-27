//
//  SavedList.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// The list a machine's agent told last, as this phone keeps it between two runs: to
/// show something until the machine tells its list again, and for nothing else. It is
/// never handed to the shared library's part of the state, which has the whole list
/// told anew in each run, so a list that is old or wrong is gone with the first word
/// of the agent.
///
/// What a program did is not kept: it would say that somebody waits for an answer who
/// had one long ago.
nonisolated struct SavedList: Equatable, Sendable {
    var catalog: Catalog

    /// What the terminals were called, which a tab without a name is called after.
    var titles: [String: String] = [:]

    /// The folder each session's shell was last said to be in.
    var directories: [String: String] = [:]

    /// The sessions in which Claude Code ran.
    var claude: [String] = []
}

nonisolated extension SavedList {
    /// - Returns: `nil` while the agent has not told its list in this run.
    init?(_ known: MachineCatalog, directories: [String: String]) {
        guard let catalog = known.mirror else {
            return nil
        }

        self.catalog = catalog
        self.directories = directories
        titles = known.titles
        claude = known.statuses.filter { ProgramStatus($0.value)?.reportsAsClaudeCode == true }.keys.sorted()
    }

    /// The list as if an agent had just told it, so that it is shown by the same
    /// functions as one that is told. Claude Code is said to be there and idle.
    var asTold: MachineCatalog? {
        let machine = CatalogMachine.machine("saved")
        let idle = CatalogProgramStatus(id: "", state: RelayProgramStatus.State.idle.rawValue, app: ProgramStatus.claudeCodeName)
        let statuses = Dictionary(claude.map { ($0, [idle]) }, uniquingKeysWith: { first, _ in first })
        var state = CatalogState(zutto: "")

        _ = beginCatalog(of: machine, in: &state)
        catalogReduce(catalog: &state, action: .told(machine, .snapshot(catalog, statuses: statuses, titles: titles)))

        return state.machines[machine]
    }
}
