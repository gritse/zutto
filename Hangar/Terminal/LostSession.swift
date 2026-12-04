//
//  LostSession.swift
//  Hangar
//

/// The session side of a tab whose session could not be started: nothing comes out of
/// it, and it says why. Whatever it is told does nothing.
///
/// A tab on the relay has no session inside the app to run in instead. It is handed
/// this, shows the reason in its terminal as it does for a session that went away, and
/// stays open.
final class LostSession: ShellRelaying {
    let outputs: AsyncStream<RelayOutput>
    let loss: SessionLoss?

    let isRunning = false
    let processes: ShellProcesses? = nil

    init(_ loss: SessionLoss) {
        let (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)

        // Over from the start: whoever reads it finds the end, and then the loss.
        continuation.finish()

        self.outputs = outputs
        self.loss = loss
    }

    func start(executable: String, environment: [String], name: String, directory: String) {}

    func write(_ bytes: ArraySlice<UInt8>) {}

    func resize(to size: TerminalSize) {}

    func restyle(_ colors: WindowColors, ifChanged: Bool) {}

    func attach() {}

    func detach() {}

    func show(_ bytes: [UInt8]) {}

    func clearProgramStatus() {}

    func giveBack(_ bytes: Int) {}

    func terminate() {}

    func close() {}
}
