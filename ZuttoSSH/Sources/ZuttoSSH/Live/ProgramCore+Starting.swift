//
//  ProgramCore+Starting.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// How a program is started, and what is said when it is not.
extension ProgramCore {
    /// Opens a channel on the connection and has the command run in it, on the
    /// connection's event loop.
    ///
    /// - Returns: The program once the machine said that it runs, or an `SSHTrouble`.
    static func start(
        _ command: String,
        on channel: any Channel,
        fate: LinkFate,
        limits: SSHLimits,
        within limit: Duration
    ) -> EventLoopFuture<LiveProgram> {
        let loop = channel.eventLoop

        guard let ssh = try? channel.pipeline.syncOperations.handler(type: NIOSSHHandler.self) else {
            return loop.makeFailedFuture(SSHTrouble.ended(fate.end ?? .closedHere))
        }

        let arrivals = Arrivals()
        let shared = ProgramShared()
        let core = ProgramCore(command: command, limits: limits, fate: fate, arrivals: arrivals, shared: shared, loop: loop)
        let opened = loop.makePromise(of: (any Channel).self)

        ssh.createChannel(opened, channelType: .session) { child, _ in
            child.eventLoop.makeCompletedFuture {
                try child.pipeline.syncOperations.addHandler(core)
            }
        }

        opened.futureResult.assumeIsolated().whenFailure { error in
            core.failStart(error)
        }

        // A machine that says nothing is not waited for, and a program that comes
        // after the limit is ended unseen.
        let tooLate = loop.assumeIsolated().scheduleTask(in: TimeAmount(limit)) {
            core.giveUpStarting()
        }

        let program = core.started.futureResult.assumeIsolated().map {
            LiveProgram(core: core, arrivals: arrivals, shared: shared, loop: loop)
        }

        return program.nonisolated().always { _ in
            tooLate.cancel()
        }
    }

    func giveUpStarting() {
        guard !isStartSettled else {
            return
        }

        isGivenUp = true
        failStart(SSHTrouble.programNotStarted)
    }

    func failStart(_ error: any Error) {
        guard !isStartSettled else {
            return
        }

        isStartSettled = true
        started.fail(startTrouble(of: error))
        context?.close(promise: nil)
    }

    /// What an error means for a program that does not run yet. A machine that takes
    /// no more channels says nothing against the connection.
    func startTrouble(of error: any Error) -> SSHTrouble {
        if let trouble = error as? SSHTrouble {
            return trouble
        }

        if let error = error as? NIOSSHError, error.type == .channelSetupRejected {
            return .channelRefused
        }

        if let end = fate.end {
            return .ended(end)
        }

        return .programNotStarted
    }
}
