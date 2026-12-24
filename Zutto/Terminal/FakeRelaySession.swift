//
//  FakeRelaySession.swift
//  Zutto
//

import ZuttoProtocol

/// Stands in for the session side in tests: it records what it was told and starts no
/// shell. What the window is to get is handed to it with `emit`.
final class FakeRelaySession: ShellRelaying {
    /// One thing the fake was told.
    enum Call: Equatable {
        case start(ShellStart)
        case write([UInt8])
        case resize(TerminalSize)
        case restyle(WindowColors, ifChanged: Bool = false)
        case attach
        case detach
        case show([UInt8])
        case clearProgramStatus
        case giveBack(Int)
        case terminate
        case close
    }

    let outputs: AsyncStream<RelayOutput>

    /// Everything the fake was told, in order.
    private(set) var calls: [Call] = []

    var isRunning = false
    var processes: ShellProcesses?

    /// Whether the fake stands for a session on this Mac. A test of a tab on another
    /// machine says that it does not.
    var isOnThisMac = true

    /// Whether the window takes the connection up again when it ends without a word.
    var reconnectsWhenLost = false

    private(set) var loss: SessionLoss?

    private let continuation: AsyncStream<RelayOutput>.Continuation

    init() {
        (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)
    }

    /// Hands the window an output, as the relay would.
    func emit(_ output: RelayOutput) {
        continuation.yield(output)
    }

    /// The session goes away without the window's doing, for this reason: nothing
    /// more comes out, and its shell counts as not running.
    func lose(_ loss: SessionLoss) {
        self.loss = loss

        isRunning = false
        processes = nil

        continuation.finish()
    }

    func start(_ start: ShellStart) {
        calls.append(.start(start))
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        calls.append(.write(Array(bytes)))
    }

    func resize(to size: TerminalSize) {
        calls.append(.resize(size))
    }

    func restyle(_ colors: WindowColors, ifChanged: Bool = false) {
        calls.append(.restyle(colors, ifChanged: ifChanged))
    }

    func attach() {
        calls.append(.attach)
    }

    func detach() {
        calls.append(.detach)
    }

    func show(_ bytes: [UInt8]) {
        calls.append(.show(bytes))
    }

    func clearProgramStatus() {
        calls.append(.clearProgramStatus)
    }

    func giveBack(_ bytes: Int) {
        calls.append(.giveBack(bytes))
    }

    func terminate() {
        calls.append(.terminate)
    }

    func close() {
        calls.append(.close)
        continuation.finish()
    }
}
