//
//  ProgramMode+Options.swift
//  Zutto Agent
//

import ZuttoRelay

// What the words after `daemon` and `connect` mean.

nonisolated extension ProgramMode {
    /// What `daemon` with these words after it means.
    static func daemon(options: [String]) -> ProgramMode {
        // A test's holders' program comes last, after a socket.
        if options.count >= 4, options[options.count - 2] == DaemonProgram.holderShellOption, options.last?.hasPrefix("/") == true {
            guard case .daemon(let socket?, let catalog, let agent, nil, nil) = daemon(options: Array(options.dropLast(2))) else {
                return .usage
            }

            return .daemon(socket: socket, catalog: catalog, agent: agent, holderShell: options.last)
        }

        if options.isEmpty {
            return .daemon(socket: nil)
        }

        // The one the `connect` that started it reads.
        if options.count == 2, options[0] == DaemonProgram.readyOption {
            guard let ready = Int32(options[1]), ready >= 0 else {
                return .usage
            }

            return .daemon(socket: nil, ready: ready)
        }

        guard [2, 4, 6].contains(options.count), options.allSatisfy({ !$0.isEmpty }) else {
            return .usage
        }

        guard options[0] == DaemonProgram.socketOption, options[1].hasPrefix("/") else {
            return .usage
        }

        guard options.count > 2 else {
            return .daemon(socket: options[1])
        }

        guard options[2] == DaemonProgram.catalogOption, options[3].hasPrefix("/") else {
            return .usage
        }

        guard options.count == 6 else {
            return .daemon(socket: options[1], catalog: options[3])
        }

        guard options[4] == DaemonProgram.agentOption, let agent = Int(options[5]), agent >= 0 else {
            return .usage
        }

        return .daemon(socket: options[1], catalog: options[3], agent: agent)
    }

    /// What `connect` with these words after it means.
    static func connect(options: [String]) -> ProgramMode {
        if options.isEmpty {
            return .connect(socket: nil, catalog: nil)
        }

        guard options.count == 4,
              options[0] == DaemonProgram.socketOption, options[1].hasPrefix("/"),
              options[2] == DaemonProgram.catalogOption, options[3].hasPrefix("/")
        else {
            return .usage
        }

        return .connect(socket: options[1], catalog: options[3])
    }
}
