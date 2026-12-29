//
//  FakeMachineConnection.swift
//  ZuttoTests
//

@testable import Zutto
@testable import ZuttoRelay

/// An app's way to a machine that a test plays: it reaches nothing, records what it
/// was asked, hands out programs the test plays (`FakeMachineProgram`), and can be
/// told that the machine is not reached or runs no program.
///
/// It keeps to what `MachineConnection` asks of whoever fills it. A doubt ends
/// nothing: the next `whenOpen()` proves the connection, and replaces it only when it
/// does not answer (`answers`), or was said to be dead, which ends every program that
/// rode it. And it stops
/// the test when it is used off the main actor, which the compiler does not check
/// everywhere.
@MainActor
final class FakeMachineConnection: MachineConnection {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case whenOpen
        case run(AgentCommand)
        case doubt
        case replace
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// Why no connection can be made, or `nil` for a machine that is reached.
    var failure: SessionLaunchError?

    /// Why no program can be run on the connection, or `nil`.
    var runFailure: SessionLaunchError?

    /// Awaited before a connection is said to be open, so that a test can hold one.
    var beforeOpening: () async -> Void = {}

    /// Awaited before a program is run, as a way to a machine that takes a moment to
    /// start one.
    var beforeRunning: () async -> Void = {}

    /// Called with each program as it is run, for a test that plays what the
    /// machine says first.
    var onRun: (FakeMachineProgram, AgentCommand) -> Void = { _, _ in }

    /// Whether the connection answers when it is proven after a doubt.
    var answers = true

    /// Every program that was run, in order.
    private(set) var programs: [FakeMachineProgram] = []

    /// How many connections were made: the first, and one for each that was replaced.
    private(set) var made = 0

    /// The programs that ride the connection there is now.
    private var riding: [FakeMachineProgram] = []

    private var isDoubted = false
    private var isDead = false

    func whenOpen() async -> SessionLaunchError? {
        MainActor.preconditionIsolated("A machine's connection is waited for on the main actor")

        calls.append(.whenOpen)

        await beforeOpening()

        if let failure {
            return failure
        }

        if made == 0 {
            made = 1
        } else if isDead || (isDoubted && !answers) {
            makeAnother()
        }

        isDoubted = false
        isDead = false

        return nil
    }

    func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram {
        MainActor.preconditionIsolated("A program is run on a machine's connection on the main actor")

        calls.append(.run(command))

        await beforeRunning()

        if let runFailure {
            throw runFailure
        }

        let program = FakeMachineProgram()

        programs.append(program)
        riding.append(program)
        onRun(program, command)

        return program
    }

    func doubt() {
        MainActor.preconditionIsolated("A machine's connection is put in doubt on the main actor")

        calls.append(.doubt)
        isDoubted = true
    }

    func replace() {
        MainActor.preconditionIsolated("A machine's connection is replaced on the main actor")

        calls.append(.replace)
        isDead = true
    }

    /// Whether the fake counts its connections, as the Mac's way does.
    var isNumbered = false

    var number: Int? {
        isNumbered ? made : nil
    }

    /// The connection did not answer: another takes its place, and what rode it ends
    /// as a program whose connection went.
    private func makeAnother() {
        let gone = riding

        riding = []
        made += 1

        for program in gone {
            program.end(.cutShort, said: "the connection to the machine was replaced")
        }
    }
}
