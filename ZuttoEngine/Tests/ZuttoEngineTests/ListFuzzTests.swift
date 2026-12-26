//
//  ListFuzzTests.swift
//  ZuttoEngineTests
//

import Foundation
import Observation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// Many catalogs one after the other on one connected machine, each a little other
/// than the one before, with some of the objects held by the test as a screen would.
/// After each, what the interface promises is checked: a property tells whoever
/// read it when it changed and nobody otherwise; the tree a screen walks is what
/// the state shows; the lookups have what is listed and nothing else; one id has
/// one object, also for a thing that comes back; a thing that went says what it
/// said; and the sums are the machine's.
///
/// A run takes 300 catalogs from each seed, or as many as `ZUTTO_FUZZ_STEPS` says.
@MainActor
@Suite(.timeLimit(.minutes(8)))
struct ListFuzzTests {
    private static var steps: Int {
        ProcessInfo.processInfo.environment["ZUTTO_FUZZ_STEPS"].flatMap(Int.init).map { max($0, 1) } ?? 300
    }

    private struct Random: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15

            var z = state

            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB

            return z ^ (z >> 31)
        }
    }

    private nonisolated final class Told: @unchecked Sendable {
        var value = false
    }

    /// The catalog a machine's agent has, as the test changes it.
    private struct Model {
        var folders: [String: String?] = [:]
        var folderNames: [String: String] = [:]
        var workspaces: [String: String?] = [:]
        var workspaceNames: [String: String] = [:]
        var order: [String] = []
        var sessions: [(id: String, workspace: String, name: String?)] = []
        var statuses: [String: String] = [:]
        var titles: [String: String] = [:]

        func leadsBack(_ folder: String, to other: String) -> Bool {
            var next: String? = folder
            var steps = 0

            while let one = next, steps < 20 {
                if one == other {
                    return true
                }

                next = folders[one] ?? nil
                steps += 1
            }

            return false
        }

        mutating func change(_ random: inout Random) {
            let folderPool = (1...5).map { Listing.id("F0", $0) }
            let workspacePool = (1...8).map { Listing.id("A0", $0) }
            let sessionPool = (1...20).map { Listing.id("50", $0) }
            let names = ["one", "two", "three"]
            let states = ["idle", "working", "done", "blocked", "error"]

            for _ in 0..<Int.random(in: 1...3, using: &random) {
                switch Int.random(in: 0..<14, using: &random) {
                case 0:
                    let id = folderPool.randomElement(using: &random)!

                    if folders[id] == nil {
                        folders[id] = .some(folders.keys.sorted().randomElement(using: &random).flatMap { Bool.random(using: &random) ? $0 : nil })
                        folderNames[id] = names.randomElement(using: &random)!
                        order.append(id)
                    }

                case 1:
                    // A folder goes: what is in it goes to the top level.
                    if let id = folders.keys.sorted().randomElement(using: &random) {
                        folders[id] = nil
                        order.removeAll { $0 == id }

                        for (other, parent) in folders where parent == id {
                            folders[other] = .some(nil)
                        }

                        for (other, parent) in workspaces where parent == id {
                            workspaces[other] = .some(nil)
                        }
                    }

                case 2:
                    // A folder into another, or out.
                    if let id = folders.keys.sorted().randomElement(using: &random) {
                        let into = folders.keys.sorted().randomElement(using: &random).flatMap { Bool.random(using: &random) ? $0 : nil }

                        if let into, leadsBack(into, to: id) {
                            break
                        }

                        folders[id] = .some(into)
                    }

                case 3:
                    let id = workspacePool.randomElement(using: &random)!

                    if workspaces[id] == nil {
                        workspaces[id] = .some(folders.keys.sorted().randomElement(using: &random).flatMap { Bool.random(using: &random) ? $0 : nil })
                        order.append(id)
                    }

                case 4:
                    if let id = workspaces.keys.sorted().randomElement(using: &random) {
                        workspaces[id] = nil
                        workspaceNames[id] = nil
                        order.removeAll { $0 == id }
                        sessions.removeAll { $0.workspace == id }
                    }

                case 5:
                    if let id = workspaces.keys.sorted().randomElement(using: &random) {
                        workspaces[id] = .some(folders.keys.sorted().randomElement(using: &random).flatMap { Bool.random(using: &random) ? $0 : nil })
                    }

                case 6:
                    if let id = workspaces.keys.sorted().randomElement(using: &random) {
                        workspaceNames[id] = Bool.random(using: &random) ? names.randomElement(using: &random)! : nil
                    }

                case 7, 8:
                    let id = sessionPool.randomElement(using: &random)!

                    if !sessions.contains(where: { $0.id == id }), let workspace = workspaces.keys.sorted().randomElement(using: &random) {
                        sessions.insert((id, workspace, Bool.random(using: &random) ? names.randomElement(using: &random)! : nil), at: Int.random(in: 0...sessions.count, using: &random))
                    }

                case 9:
                    if !sessions.isEmpty {
                        let gone = sessions.remove(at: Int.random(in: 0..<sessions.count, using: &random))

                        statuses[gone.id] = nil
                        titles[gone.id] = nil
                    }

                case 10:
                    // A tab moves, within its workspace or to another.
                    if !sessions.isEmpty, let workspace = workspaces.keys.sorted().randomElement(using: &random) {
                        var moved = sessions.remove(at: Int.random(in: 0..<sessions.count, using: &random))

                        moved.workspace = workspace
                        sessions.insert(moved, at: Int.random(in: 0...sessions.count, using: &random))
                    }

                case 11:
                    if let session = sessions.randomElement(using: &random) {
                        statuses[session.id] = Bool.random(using: &random) ? states.randomElement(using: &random)! : nil
                    }

                case 12:
                    if let session = sessions.randomElement(using: &random) {
                        titles[session.id] = Bool.random(using: &random) ? names.randomElement(using: &random)! + " title" : nil
                    }

                default:
                    order.shuffle(using: &random)
                }
            }
        }

        func event(revision: Int) -> CatalogEvent {
            let catalog = Catalog(
                id: "C0000000-0000-4000-8000-00000000F022",
                revision: revision,
                workspaces: workspaces.keys.sorted().enumerated().map { CatalogWorkspace(id: $1, number: $0 + 1, name: workspaceNames[$1], folder: workspaces[$1] ?? nil) },
                sessions: sessions.map { CatalogSession(id: $0.id, socket: "", workspace: $0.workspace, name: $0.name) },
                folders: folders.keys.sorted().map { CatalogFolder(id: $0, name: folderNames[$0] ?? "F", folder: folders[$0] ?? nil) },
                order: order
            )

            return .snapshot(catalog, statuses: statuses.mapValues { [CatalogProgramStatus(id: "", state: $0)] }, titles: titles)
        }
    }

    private let bench = Bench(keychain: [.installation: Golden.installation])

    @Test(arguments: [1, 2]) func manyCatalogsOneAfterTheOther(seed: Int) async throws {
        var random = Random(state: UInt64(seed))
        var model = Model()

        bench.agents["attic.example"].agent.catalog = Catalog(id: "C0000000-0000-4000-8000-00000000F022")

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample("Attic", host: "attic.example")))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answerNewest(.loggedIn)

        #expect(await eventually { machine.standing == .connected && machine.items != nil })

        // What the test holds, as a screen holds a row's object.
        var heldTabs: [WorkspaceTab.ID: WorkspaceTab] = [:]
        var heldWorkspaces: [Workspace.ID: Workspace] = [:]
        var heldFolders: [WorkspaceFolder.ID: WorkspaceFolder] = [:]

        // What a held object said when it was found gone.
        var goneTabs: [WorkspaceTab.ID: TabShown] = [:]
        var goneWorkspaces: [Workspace.ID: (WorkspaceShown, [ObjectIdentifier])] = [:]
        var goneFolders: [WorkspaceFolder.ID: FolderShown] = [:]

        var problems: [String: Int] = [:]
        var first: [String] = []
        var cameBack = 0
        var checks = 0

        func problem(_ kind: String, _ what: @autoclosure () -> String, step: Int) {
            problems[kind, default: 0] += 1

            if first.count < 12 {
                first.append("step \(step): \(kind): \(what())")
            }
        }

        for step in 1...Self.steps {
            model.change(&random)

            // Who reads what, before the change.
            var watches: [(name: String, told: Told, differs: () -> Bool, exact: Bool)] = []

            func watch<Value: Equatable>(_ name: String, exact: Bool = true, _ read: @escaping () -> Value) {
                let before = read()
                let told = Told()

                withObservationTracking {
                    _ = read()
                } onChange: {
                    told.value = true
                }

                watches.append((name, told, { read() != before }, exact))
            }

            var folders: [WorkspaceFolder] = []

            func collect(_ items: [ListItem]) {
                for case .folder(let folder) in items {
                    folders.append(folder)
                    collect(folder.items)
                }
            }

            collect(machine.items ?? [])

            let everyFolder = Array(Set(folders.map(ObjectIdentifier.init)).count == folders.count ? folders : []) + heldFolders.values.filter { held in !folders.contains { $0 === held } }
            let everyWorkspace = (machine.workspaces ?? []) + heldWorkspaces.values.filter { held in !(machine.workspaces ?? []).contains { $0 === held } }
            let listedTabs = (machine.workspaces ?? []).flatMap(\.tabs)
            let everyTab = listedTabs + heldTabs.values.filter { held in !listedTabs.contains { $0 === held } }

            watch("machine.items") { machine.items }
            watch("machine.workspaces") { machine.workspaces }
            watch("machine.counts") { machine.counts }
            watch("machine.standing and name") { [machine.standing == .connected ? "c" : "n", machine.name, machine.sameAs?.rawValue ?? ""] }
            watch("store.machines") { store.machines }
            watch("store.counts") { store.counts }
            watch("store.tabsWithNews") { store.tabsWithNews }

            for folder in everyFolder {
                watch("folder.name") { folder.name }
                watch("folder.items") { folder.items }
                watch("folder.signal") { folder.signal }
                watch("folder.counts") { folder.counts }
            }

            for workspace in everyWorkspace {
                watch("workspace.label") { workspace.label }
                watch("workspace.name") { workspace.name }
                watch("workspace.icon and colour") { [workspace.icon, workspace.color?.rawValue] }
                watch("workspace.tabs") { workspace.tabs }
                watch("workspace.signal") { workspace.signal }
                watch("workspace.counts") { workspace.counts }
                watch("workspace.runsClaudeCode") { workspace.runsClaudeCode }
            }

            for tab in everyTab {
                watch("tab.workspace") { tab.workspace }
                watch("tab.label") { tab.label }
                watch("tab.name") { tab.name }
                watch("tab.directory") { tab.directory }
                watch("tab.signal") { tab.signal }
                watch("tab.signalSince") { tab.signalSince }
                watch("tab.runsClaudeCode") { tab.runsClaudeCode }
                watch("tab.phase") { tab.phase }
                watch("tab.running") { tab.running }
            }

            store.send(.catalog(.told(id.catalog, model.event(revision: step))))

            // A property tells whoever read it when its value changed, and nobody otherwise.
            for one in watches {
                checks += 1

                if one.told.value, !one.differs() {
                    problem("told though nothing changed: \(one.name)", "", step: step)
                } else if !one.told.value, one.differs() {
                    problem("changed and not told: \(one.name)", "", step: step)
                }
            }

            // What the state shows, made anew.
            var maker = ShownMaker()

            guard let list = maker.make(store.state).shown.machines[id]?.list, let items = machine.items, let workspaces = machine.workspaces else {
                problem("no list", "", step: step)

                continue
            }

            if items.map(\.id) != list.items {
                problem("machine.items differ from what is shown", "", step: step)
            }

            if workspaces.map(\.id) != list.workspaces {
                problem("machine.workspaces differ from what is shown", "", step: step)
            }

            if machine.counts != list.counts {
                problem("machine.counts differ", "", step: step)
            }

            // The tree a screen walks: every object in it is the one the lookups hand out and says what is shown.
            var walkedWorkspaces: [Workspace] = []
            var walkedFolders: [WorkspaceFolder] = []

            func walk(_ items: [ListItem], depth: Int) {
                guard depth < 30 else {
                    problem("a folder inside itself", "", step: step)

                    return
                }

                for item in items {
                    switch item {
                    case .workspace(let workspace):
                        walkedWorkspaces.append(workspace)

                    case .folder(let folder):
                        walkedFolders.append(folder)

                        if let shown = list.folders[folder.id] {
                            if FolderShown(folder) != shown {
                                problem("a listed folder says something else than is shown", "\(folder.id.rawValue)", step: step)
                            }
                        } else {
                            problem("a list holds a folder that is not shown", "\(folder.id.rawValue)", step: step)
                        }

                        walk(folder.items, depth: depth + 1)
                    }
                }
            }

            walk(items, depth: 0)

            if walkedWorkspaces != workspaces {
                problem("the workspaces walked are not machine.workspaces", "", step: step)
            }

            if Set(walkedFolders.map(\.id)) != Set(list.folders.keys) || walkedFolders.count != list.folders.count {
                problem("the folders walked are not the folders shown", "", step: step)
            }

            var walkedTabs: [WorkspaceTab] = []

            for workspace in walkedWorkspaces {
                if store.workspace(workspace.id) !== workspace {
                    problem("a listed workspace is not the one the lookup hands out", "", step: step)
                }

                if let shown = list.shownWorkspaces[workspace.id] {
                    if WorkspaceShown(workspace) != shown {
                        problem("a listed workspace says something else than is shown", "\(workspace.id.rawValue) \(WorkspaceShown(workspace)) / \(shown)", step: step)
                    }
                } else {
                    problem("a list holds a workspace that is not shown", "", step: step)
                }

                for tab in workspace.tabs {
                    walkedTabs.append(tab)

                    if store.tab(tab.id) !== tab {
                        problem("a listed tab is not the one the lookup hands out", "\(tab.id.rawValue)", step: step)
                    }

                    if tab.workspace != workspace.id {
                        problem("a listed tab names another workspace", "", step: step)
                    }

                    if let shown = list.tabs[tab.id] {
                        if TabShown(tab) != shown {
                            problem("a listed tab says something else than is shown", "", step: step)
                        }
                    } else {
                        problem("a list holds a tab that is not shown", "", step: step)
                    }
                }
            }

            if walkedTabs.count != list.tabs.count || Set(walkedTabs.map(\.id)).count != walkedTabs.count {
                problem("the tabs walked are not the tabs shown", "\(walkedTabs.count) / \(list.tabs.count)", step: step)
            }

            // The lookups have what is listed, and nothing else.
            for number in 1...20 {
                let tab = WorkspaceTab.ID(machine: id, session: Listing.id("50", number))

                if (store.tab(tab) != nil) != (list.tabs[tab] != nil) {
                    problem("the lookup of a tab and the list disagree", "", step: step)
                }
            }

            for number in 1...8 {
                let workspace = Workspace.ID(machine: id, workspace: Listing.id("A0", number))

                if (store.workspace(workspace) != nil) != (list.shownWorkspaces[workspace] != nil) {
                    problem("the lookup of a workspace and the list disagree", "", step: step)
                }
            }

            // The sums.
            let news = walkedTabs.filter { $0.signal?.isNews == true }

            if store.counts != machine.counts || Set(store.tabsWithNews.map(\.id)) != Set(news.map(\.id)) || store.tabsWithNews.count != news.count {
                problem("the store's sums are not the machine's", "", step: step)
            }

            if !store.tabsWithNews.allSatisfy({ store.tab($0.id) === $0 }) {
                problem("the tabs with news hold a tab that is not the listed one", "", step: step)
            }

            if zip(store.tabsWithNews, store.tabsWithNews.dropFirst()).contains(where: { ($0.signal ?? .idle) < ($1.signal ?? .idle) }) {
                problem("the tabs with news are not the most urgent first", "", step: step)
            }

            // One id, one object: what the test holds is what is listed, when it is listed.
            for tab in walkedTabs {
                if let held = heldTabs[tab.id] {
                    if held !== tab {
                        problem("a tab has another object than the one that is held", "", step: step)
                    }

                    if goneTabs[tab.id] != nil {
                        cameBack += 1
                        goneTabs[tab.id] = nil
                    }
                } else if Bool.random(using: &random) {
                    heldTabs[tab.id] = tab
                }
            }

            for workspace in walkedWorkspaces {
                if let held = heldWorkspaces[workspace.id] {
                    if held !== workspace {
                        problem("a workspace has another object than the one that is held", "", step: step)
                    }

                    if goneWorkspaces[workspace.id] != nil {
                        cameBack += 1
                        goneWorkspaces[workspace.id] = nil
                    }
                } else if Bool.random(using: &random) {
                    heldWorkspaces[workspace.id] = workspace
                }
            }

            for folder in walkedFolders {
                if let held = heldFolders[folder.id] {
                    if held !== folder {
                        problem("a folder has another object than the one that is held", "", step: step)
                    }

                    if goneFolders[folder.id] != nil {
                        cameBack += 1
                        goneFolders[folder.id] = nil
                    }
                } else if Bool.random(using: &random) {
                    heldFolders[folder.id] = folder
                }
            }

            // A held object that went says what it said, and goes on saying it.
            for (id, tab) in heldTabs where !walkedTabs.contains(where: { $0 === tab }) {
                if let said = goneTabs[id] {
                    if TabShown(tab) != said {
                        problem("a tab that went changed", "", step: step)
                    }
                } else {
                    goneTabs[id] = TabShown(tab)
                }
            }

            for (id, workspace) in heldWorkspaces where !walkedWorkspaces.contains(where: { $0 === workspace }) {
                if let said = goneWorkspaces[id] {
                    if WorkspaceShown(workspace) != said.0 || workspace.tabs.map(ObjectIdentifier.init) != said.1 {
                        problem("a workspace that went changed", "", step: step)
                    }
                } else {
                    goneWorkspaces[id] = (WorkspaceShown(workspace), workspace.tabs.map(ObjectIdentifier.init))
                }
            }

            for (id, folder) in heldFolders where !walkedFolders.contains(where: { $0 === folder }) {
                if let said = goneFolders[id] {
                    if FolderShown(folder) != said {
                        problem("a folder that went changed", "", step: step)
                    }
                } else {
                    goneFolders[id] = FolderShown(folder)
                }
            }

            // Now and then a screen lets go of something.
            if Int.random(in: 0..<4, using: &random) == 0, let id = heldTabs.keys.sorted(by: { $0.rawValue < $1.rawValue }).randomElement(using: &random) {
                heldTabs[id] = nil
                goneTabs[id] = nil
            }

            if Int.random(in: 0..<6, using: &random) == 0, let id = heldWorkspaces.keys.sorted(by: { $0.rawValue < $1.rawValue }).randomElement(using: &random) {
                heldWorkspaces[id] = nil
                goneWorkspaces[id] = nil
            }

            if Int.random(in: 0..<6, using: &random) == 0, let id = heldFolders.keys.sorted(by: { $0.rawValue < $1.rawValue }).randomElement(using: &random) {
                heldFolders[id] = nil
                goneFolders[id] = nil
            }

            // The other tests have the main actor after each catalog, as they wait by the system's time.
            await Task.yield()
        }

        print("LIST FUZZ, seed \(seed): \(Self.steps) catalogs, \(checks) readers checked, \(cameBack) held things came back")

        #expect(checks > 0 && cameBack > 0)
        #expect(problems.isEmpty, "\(problems), first: \(first)")
    }
}
