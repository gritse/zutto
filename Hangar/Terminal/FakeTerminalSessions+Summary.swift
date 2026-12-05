//
//  FakeTerminalSessions+Summary.swift
//  Hangar
//

// Parts of the call log by kind, for tests that look at one thing only.

extension FakeTerminalSessions {
    /// The tabs whose sessions are running, in the order they were started or found
    /// again. A session that moved to a new id is listed under it, where it was. A move of a tab without a
    /// session, or onto an id that has one, moved nothing.
    var running: [WorkspaceTab.ID] {
        var running: [WorkspaceTab.ID] = []

        for call in calls {
            switch call {
            case .start(let tab, _, _, _), .rejoin(let tab, _, _):
                running.append(tab)

            case .end(let tab), .letGo(let tab):
                running.removeAll { $0 == tab }

            case .move(let tab, let newTab):
                guard !running.contains(newTab) else {
                    break
                }

                running = running.map { $0 == tab ? newTab : $0 }

            default:
                break
            }
        }

        return running
    }

    /// The directory each session was asked to start in, for the tabs that were given one.
    var startDirectories: [WorkspaceTab.ID: String] {
        var directories: [WorkspaceTab.ID: String] = [:]

        for case .start(let tab, _, let directory, _) in calls {
            directories[tab] = directory
        }

        return directories
    }

    /// The command each tab's shell was asked to enter, for the tabs that were given one.
    var enteredCommands: [WorkspaceTab.ID: String] {
        var commands: [WorkspaceTab.ID: String] = [:]

        for case .enter(let tab, let command) in calls {
            commands[tab] = command
        }

        return commands
    }

    var appliedConfigs: [Config] {
        calls.compactMap { call in
            guard case .apply(let config) = call else {
                return nil
            }

            return config
        }
    }

    /// The tabs whose terminals were given keyboard focus, in order.
    var focused: [WorkspaceTab.ID] {
        calls.compactMap { call in
            guard case .focus(let tab) = call else {
                return nil
            }

            return tab
        }
    }

    /// The tabs whose terminals were cleared, in order.
    var cleared: [WorkspaceTab.ID] {
        calls.compactMap { call in
            guard case .clear(let tab) = call else {
                return nil
            }

            return tab
        }
    }
}
