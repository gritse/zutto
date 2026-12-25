//
//  Listing.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// What a machine's agent tells and what a Zutto shows of it, as the files the Mac
/// app's tests read too (`Listing/README.md`).
nonisolated enum Listing {
    /// The machine the listing is of.
    static let machine = Bench.machineID(1)
    static let name = "Attic"

    /// What the agent tells, in order.
    static let events: [CatalogEvent] = text("events.jsonl")
        .split(whereSeparator: \.isNewline)
        .compactMap { DaemonLine.decoded(CatalogEvent.self, from: Array($0.utf8)) }

    /// What a Zutto shows of it.
    static let expected = text("listing.txt")

    /// The SF Symbols a workspace's icon is chosen from on a Mac.
    static let icons = text("icons.txt").split(whereSeparator: \.isNewline).map(String.init)

    /// What the shared library's part of the state has of the machine once an
    /// agent told these lines, whatever they say.
    static func catalog(told lines: [String]) -> MachineCatalog {
        var state = CatalogState(machines: [machine.catalog: MachineCatalog()], zutto: "this run")

        for line in lines {
            if let event = DaemonLine.decoded(CatalogEvent.self, from: Array(line.utf8)) {
                catalogReduce(catalog: &state, action: .told(machine.catalog, event))
            }
        }

        return state.machines[machine.catalog] ?? MachineCatalog()
    }

    /// What the shared library's part of the state has of the machine once the
    /// agent told all of it.
    static var catalog: MachineCatalog {
        var state = CatalogState(machines: [machine.catalog: MachineCatalog()], zutto: "this run")

        for event in events {
            catalogReduce(catalog: &state, action: .told(machine.catalog, event))
        }

        return state.machines[machine.catalog] ?? MachineCatalog()
    }

    /// The id of the session of this number in the fixture, and so on.
    static func tab(_ number: Int) -> WorkspaceTab.ID {
        WorkspaceTab.ID(machine: machine, session: id("50", number))
    }

    static func workspace(_ number: Int) -> Workspace.ID {
        Workspace.ID(machine: machine, workspace: id("A0", number))
    }

    static func folder(_ number: Int) -> WorkspaceFolder.ID {
        WorkspaceFolder.ID(machine: machine, folder: id("F0", number))
    }

    static func id(_ kind: String, _ number: Int) -> String {
        "\(kind)000000-0000-4000-8000-" + String(format: "%012d", number)
    }

    private static func text(_ name: String) -> String {
        let folder = Bundle.module.url(forResource: "Listing", withExtension: nil)!

        return try! String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }
}

nonisolated extension ListShown {
    /// The list as lines, one for each folder, workspace and tab, in the list's
    /// order: what the Mac app's test writes of its sidebar, word for word.
    var listing: String {
        lines(of: items, indent: "").map { $0 + "\n" }.joined()
    }

    private func lines(of items: [ListItem.ID], indent: String) -> [String] {
        items.flatMap { item -> [String] in
            switch item {
            case .folder(let id):
                guard let folder = folders[id] else {
                    return []
                }

                return ["\(indent)folder \"\(folder.name)\" signal=\(Self.word(folder.signal)) needs=\(folder.counts[.needsYou])"]
                    + lines(of: folder.items, indent: indent + "  ")

            case .workspace(let id):
                guard let workspace = shownWorkspaces[id] else {
                    return []
                }

                let line = "\(indent)workspace \"\(workspace.label)\" icon=\(workspace.icon ?? "-") color=\(workspace.color?.rawValue ?? "-")"
                    + " signal=\(Self.word(workspace.signal)) needs=\(workspace.counts[.needsYou]) claude=\(workspace.runsClaudeCode ? "yes" : "no")"

                return [line] + workspace.tabs.compactMap { tabs[$0] }.map { tab in
                    "\(indent)  tab \"\(tab.label)\" signal=\(Self.word(tab.signal)) claude=\(tab.runsClaudeCode ? "yes" : "no")"
                }
            }
        }
    }

    private static func word(_ signal: ZuttoEngine.TabSignal?) -> String {
        switch signal {
        case nil: "-"
        case .idle?: "idle"
        case .finished?: "finished"
        case .working?: "working"
        case .failed?: "failed"
        case .needsYou?: "needs"
        }
    }
}
