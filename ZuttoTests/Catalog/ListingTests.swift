//
//  ListingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// What a machine's list says, the same on a Mac and on a phone. The engine of the
/// app for iOS makes a machine's list of what its agent tells with functions of its
/// own, and has to call every tab and workspace what the Mac calls it, with the same
/// signals in the same order and folders. So both are held to one pair of files, in
/// that engine's tests (`ZuttoEngine/Tests/ZuttoEngineTests/Listing`): the lines an
/// agent tells, and what a Zutto shows of them for a machine called "Attic". Here
/// the lines go through the window's state, with the settings as they come, and the
/// sidebar is written line by line as that engine's test writes its list.
///
/// An icon is one of a list of SF Symbols to both, and a name that is not in it is
/// no icon. The engine has a list of its own, so a third file there names them all,
/// and each side's test holds its list to it.
struct ListingTests {
    private static let folder = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "ZuttoEngine/Tests/ZuttoEngineTests/Listing")

    private static let attic = RemoteMachine.sampleMac(name: "Attic", destination: "attic")
    private static let machine = CatalogMachine.machine("Attic")

    /// The window once the machine's agent told every line, and answered `subscribe`.
    private static func told() throws -> WorkspacesState {
        let lines = try String(contentsOf: folder.appending(path: "events.jsonl"), encoding: .utf8)
        let events = lines.split(whereSeparator: \.isNewline).compactMap { DaemonLine.decoded(CatalogEvent.self, from: Array($0.utf8)) }
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [attic]
        state.catalog.machines[machine] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)

        for event in events {
            workspacesReduce(state: &state, action: .catalog(.told(machine, event)))
        }

        workspacesReduce(state: &state, action: .catalog(.replied(machine, .done(id: 1, revision: 7))))

        return state
    }

    @Test func theMacSaysWhatThePhoneSaysOfTheSameCatalog() throws {
        let state = try Self.told()
        let section = try #require(state.sidebarSections.first { $0.id == .machine(Self.attic.id) })
        let expected = try String(contentsOf: Self.folder.appending(path: "listing.txt"), encoding: .utf8)

        #expect(state.catalog.machines[Self.machine]?.phase == .ready)
        #expect(Self.lines(of: section.items, indent: "").map { $0 + "\n" }.joined() == expected)
    }

    /// The icons a workspace's is chosen from are the ones the phone knows, in the
    /// picker's order: a symbol that is added here is added to that file, and the
    /// engine's test fails until the engine has it too.
    @Test func theIconsAreTheOnesThePhoneKnows() throws {
        let names = try String(contentsOf: Self.folder.appending(path: "icons.txt"), encoding: .utf8)

        #expect(WorkspaceIconChoice.all.map(\.symbol) == names.split(whereSeparator: \.isNewline).map(String.init))
        #expect(WorkspaceIconChoice(symbol: "tortoise") == nil)
    }

    /// A folder, a workspace and a tab on a line each, in the sidebar's order: what
    /// each is called, its signal, how many of its tabs need the person, and whether
    /// Claude Code runs in it.
    private static func lines(of items: [SidebarItem], indent: String) -> [String] {
        items.flatMap { item -> [String] in
            switch item {
            case .folder(let folder):
                // A folder shows its sums only while it is collapsed: what it would show is asked of its workspaces.
                let signal = folder.everyWorkspace.compactMap(\.signal).max()
                let needs = folder.everyWorkspace.compactMap(\.needsInputCount).reduce(0, +)

                return ["\(indent)folder \"\(folder.name)\" signal=\(word(signal)) needs=\(needs)"] + lines(of: folder.items, indent: indent + "  ")

            case .workspace(let workspace):
                let line = "\(indent)workspace \"\(workspace.displayName(following: .tab))\" icon=\(workspace.icon?.symbol ?? "-") color=\(workspace.color?.rawValue ?? "-")"
                    + " signal=\(word(workspace.signal)) needs=\(workspace.needsInputCount ?? 0) claude=\(workspace.isRunningClaudeCode ? "yes" : "no")"

                return [line] + workspace.tabs.map { tab in
                    "\(indent)  tab \"\(workspace.label(of: tab.id, isNumbered: false))\" signal=\(word(tab.signal)) claude=\(tab.isRunningClaudeCode ? "yes" : "no")"
                }
            }
        }
    }

    private static func word(_ signal: TabSignal?) -> String {
        switch signal {
        case nil: "-"
        case .idle?: "idle"
        case .finished?: "finished"
        case .working?: "working"
        case .failed?: "failed"
        case .needsInput?: "needs"
        }
    }
}
