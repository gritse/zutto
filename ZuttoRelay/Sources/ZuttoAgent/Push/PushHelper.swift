//
//  PushHelper.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Hands messages to the server through a program of its own for each, this one started
/// again as `zutto-session push` (`PushProgram`): on Linux, where what speaks HTTPS can end
/// the process it runs in (`PushSender`), which must not be the agent's.
///
/// The program is handed the message on its standard input, never as an argument, which
/// every user of the machine can read. It has a limit of time and is killed with whatever it
/// started when that is over or the try is broken off (`ProgramOutput`). It ends without
/// saying how, crashes among it, when it prints no answer.
nonisolated struct PushHelper: PushSending {
    /// How long the program may take: longer than the try it makes.
    static let limit = Duration.seconds(30)

    /// How many run at one time. Each has some 30 MB, and an agent that starts again can
    /// have a message for every tab.
    static let mostAtOnce = 4

    /// The most that is read of what it prints.
    private static let outputLimit = 4 << 10

    /// The files the program can be started from, in the order they are tried.
    private let executables: [String]
    private let words: [String]
    private let environment: [String: String]
    private let limit: Duration
    private let turns = PushTurns(Self.mostAtOnce)

    init(
        executables: [String],
        words: [String] = [DaemonProgram.pushWord],
        environment: [String: String] = ProcessInfo.processInfo.environment,
        limit: Duration = PushHelper.limit
    ) {
        self.executables = executables
        self.words = words
        self.environment = environment
        self.limit = limit
    }

    func send(_ message: PushMessage) async -> PushAnswer {
        await turns.take()

        let answer = await run(message)

        await turns.giveBack()

        return answer
    }

    private func run(_ message: PushMessage) async -> PushAnswer {
        guard !Task.isCancelled else {
            return .later(after: nil, why: "broken off")
        }

        guard let line = try? JSONEncoder().encode(message) else {
            return .refused("unwritable")
        }

        for executable in executables {
            let ran = await ProgramOutput.run(
                executable,
                arguments: words,
                environment: environment,
                line: line,
                within: limit,
                limit: Self.outputLimit
            )

            switch ran {
            case .notStarted:
                continue

            case .cutShort:
                return .later(after: nil, why: "the helper gave no answer in time")

            case .printed(let printed):
                return (try? JSONDecoder().decode(PushAnswer.self, from: printed))
                    ?? .later(after: nil, why: printed.isEmpty ? "the helper ended without an answer" : "the helper's answer cannot be read")
            }
        }

        return .later(after: nil, why: "the helper could not be started")
    }
}
