//
//  PlayedCatalog.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

/// What a played machine's agent keeps and tells, made from a made-up machine's
/// items: its catalog, and by session what a program reports, the terminal's title
/// and what runs there. Each made-up tab also says what its terminal shows.
nonisolated struct PlayedCatalog {
    var catalog: Catalog
    var statuses: [String: [CatalogProgramStatus]] = [:]
    var titles: [String: String] = [:]
    var facts: [String: CatalogFacts] = [:]
    var screens: [String: PreviewScreen] = [:]
    var demos: [String: DemoTab] = [:]

    /// - Parameters:
    ///   - items: The machine's list.
    ///   - home: The home folder there, where a tab is that says no folder.
    ///   - now: The moment by the machine's clock, which the times count back from.
    ///   - makeID: Makes the id of the catalog and of each thing in it.
    init(_ items: [PreviewItem], home: String, now: Date, makeID: () -> String) {
        var workspaces: [CatalogWorkspace] = []
        var folders: [CatalogFolder] = []
        var sessions: [CatalogSession] = []
        var order: [String] = []

        catalog = Catalog(id: makeID(), revision: 1)

        func add(_ items: [PreviewItem], to folder: String?) {
            for item in items {
                switch item {
                case .folder(let name, let inside):
                    let id = makeID()

                    folders.append(CatalogFolder(id: id, name: name, folder: folder))
                    order.append(id)
                    add(inside, to: id)

                case .workspace(let name, let icon, let color, let tabs):
                    let id = makeID()

                    workspaces.append(CatalogWorkspace(
                        id: id,
                        number: workspaces.count + 1,
                        name: name.isEmpty ? nil : name,
                        icon: icon,
                        color: color?.rawValue,
                        folder: folder
                    ))

                    order.append(id)

                    for tab in tabs {
                        sessions.append(session(of: tab, in: id, home: home, now: now, id: makeID()))
                    }
                }
            }
        }

        add(items, to: nil)

        catalog = Catalog(id: catalog.id, revision: 1, workspaces: workspaces, sessions: sessions, folders: folders, order: order)
    }

    /// The session of a made-up tab, with what its agent tells beside it.
    private mutating func session(of tab: PreviewTab, in workspace: String, home: String, now: Date, id: String) -> CatalogSession {
        let directory = tab.directory ?? home

        var session = CatalogSession(
            id: id,
            socket: PlayedZutto.socketFolder + "/" + id,
            workspace: workspace,
            name: tab.isNamed ? tab.label : nil,
            directory: directory
        )

        screens[id] = tab.runsClaudeCode ? .claudeCode : .shell
        demos[id] = tab.demo

        if !tab.isNamed {
            titles[id] = tab.label
        }

        if let ended = tab.ended {
            session.state = .ended
            session.endReason = Self.reason(of: ended)

            return session
        }

        if let record = Self.record(of: tab.signal, since: tab.since, isClaudeCode: tab.runsClaudeCode, now: now) {
            statuses[id] = [record]
        }

        switch tab.running {
        case .prompt:
            facts[id] = CatalogFacts(directory: directory, executable: "/bin/zsh", pid: 1, atPrompt: true)

        case .program(let name):
            facts[id] = CatalogFacts(directory: directory, executable: "/usr/bin/" + name, pid: 1, atPrompt: false)

        // The agent could not tell, or did not look.
        default:
            facts[id] = CatalogFacts(directory: directory)
        }

        return session
    }

    /// What a program reports of itself so that a tab shows this signal, or `nil`
    /// for one that reports nothing.
    ///
    /// - Parameter since: How long ago the state began; `nil` for an agent that
    ///   says no times.
    static func record(of signal: TabSignal?, since: Duration?, isClaudeCode: Bool, now: Date) -> CatalogProgramStatus? {
        guard signal != nil || isClaudeCode else {
            return nil
        }

        let state: RelayProgramStatus.State = switch signal {
        case .idle, nil: .idle
        case .finished: .done
        case .working: .working
        case .failed: .error
        case .needsYou: .blocked
        }

        let entered = since.map { ago in
            let seconds = Double(ago.components.seconds) + Double(ago.components.attoseconds) / 1e18

            return [state.rawValue: Int((now.timeIntervalSince1970 - seconds) * 1000)]
        }

        return CatalogProgramStatus(id: "", state: state.rawValue, app: isClaudeCode ? ProgramStatus.claudeCodeName : nil, entered: entered)
    }

    /// The word an agent keeps with a session that ended so.
    private static func reason(of ending: WorkspaceTab.Ending) -> CatalogEndReason? {
        switch ending {
        case .shellEnded: .exited
        case .lost: .lost
        case .asked: .asked
        case .renewing: .renewing
        default: nil
        }
    }
}
