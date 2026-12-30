//
//  AgentSystem.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// What the agent's program is on the system it runs on, which the program's entry
/// hands the agent (`AgentProgram`): Zutto Agent's bundle on a Mac
/// (`AgentSystem.ofThisApp`), or `zutto-session`, the tool, which takes the agent's
/// words on a socket of a test's own, and is the agent of a Linux machine in its own
/// places (`AgentSystem.tool`, `ToolAgent`).
///
/// What takes reading a bundle or a folder is read when it is asked for, so that what
/// does not need it, as `connect` and `attach` through the stable link, reads none.
nonisolated struct AgentSystem {
    /// How the program's command line is read.
    let reading: ProgramMode.Reading

    /// This program as a session's program, what a session and a holder run, or
    /// `nil` when it does not know where it is.
    let program: () -> SessionProgram?

    /// Which of the holders the system lists are this agent's, from the path of its
    /// program with every link followed (`HolderKinship`).
    let kinship: @Sendable (_ executable: String) -> any HolderKinship

    /// Where the program is, as its `hello` says it, for the log, or `nil` for the
    /// program a session is started from.
    let executable: String?

    /// Which build the program is, read when a daemon asks, or `nil` where it cannot
    /// be read or there is none.
    let build: () -> ProgramBuild?

    /// Where the program stands against another agent that keeps the catalog
    /// (`AgentOrder`), with the number a test has it say or its own, or `nil` when
    /// its own cannot be read, which it says in the log.
    let order: (_ said: Int?, _ log: SessionLog) -> AgentOrder?

    /// The folder of the link to `zutto`, the app's tool, which the holders' shells
    /// are told, or `nil`.
    let tools: () -> String?

    /// What `daemon` alone becomes, with the order and the descriptor it says on
    /// whether it serves the catalog: the daemon of the program's own place, or `nil`
    /// where it has none, and it says how it is started.
    let ownDaemon: (@MainActor (_ program: SessionProgram, _ order: AgentOrder?, _ ready: Int32?, _ log: SessionLog) async -> Int32)?

    /// What `connect` alone becomes: the agent's socket of the program's own place,
    /// or `nil` where it has none, and it says how it is started.
    let ownConnect: (@MainActor () async -> Int32)?

    /// What hands messages to phones to the push server, made once for a daemon's life: the
    /// agent itself on a Mac, and a program of its own for each message where the tool is the
    /// agent (`PushHelper`).
    let sending: () -> any PushSending

    /// What the program calls the agent in what `connect` says of it, also on a
    /// socket that was named: Zutto Agent on a Mac, its agent on Linux, where the
    /// agent is the program itself.
    var agentName = AgentBridge.zuttoAgent
}

extension AgentSystem {
    /// `zutto-session`, which takes the agent's words on a socket of its own: for
    /// tests, and by hand; and on Linux, where it is the agent, `daemon` and `connect`
    /// alone in its own places (`ToolAgent`). Its holders are started from the file
    /// this process runs (`Platform.programToStart`), which an update may have
    /// replaced, under the tool's path or name, which the system shows for them
    /// (`SessionProgram.firstWord`), every holder listed is its own, as it is one
    /// program (`OneProgramKinship`), its number is the one it was built with, and it
    /// was installed when the file it runs last changed.
    static var tool: AgentSystem {
        let file = Platform.thisProgram
        let kinship: @Sendable (String) -> any HolderKinship = { _ in OneProgramKinship() }
        let sending: () -> any PushSending = {
            // The file this process runs, and no other (`PushHelper`).
            Platform.programToStart.map { PushHelper(executable: $0) } ?? NoPushSending()
        }
        var ownDaemon: (@MainActor (_ program: SessionProgram, _ order: AgentOrder?, _ ready: Int32?, _ log: SessionLog) async -> Int32)?

        // On Linux the tool is the agent, in its own places.
        if Platform.toolIsTheAgent {
            ownDaemon = { program, order, ready, log in
                await ToolAgent.daemon(program: program, order: order, ready: ready, kinship: kinship, sending: sending(), log: log)
            }
        }

        return AgentSystem(
            reading: .tool,
            program: {
                Platform.programToStart.map { SessionProgram.tool(at: $0, firstWord: file ?? SessionProgram.toolName) }
            },
            kinship: kinship,
            executable: file,
            build: { nil },
            order: { said, log in
                guard let number = said ?? CompiledNumber.agent else {
                    log.error("The program has no build number: it never takes the catalog from another agent")

                    return nil
                }

                // The file it runs, not the one at its path now, which an update may
                // have replaced.
                return AgentOrder(number: number, installed: (Platform.programToStart ?? file).flatMap(installed(_:)) ?? 0)
            },
            tools: { nil },
            ownDaemon: ownDaemon,
            ownConnect: Platform.toolIsTheAgent ? ToolAgent.connect : nil,
            sending: sending,
            agentName: Platform.toolIsTheAgent ? AgentBridge.itsAgent : AgentBridge.zuttoAgent
        )
    }

    /// When a file last changed, in microseconds since 1970, or `nil` when it is not
    /// there.
    private nonisolated static func installed(_ file: String) -> Int? {
        var status = stat()

        guard stat(file, &status) == 0 else {
            return nil
        }

        return Int(Platform.modified(status))
    }
}
