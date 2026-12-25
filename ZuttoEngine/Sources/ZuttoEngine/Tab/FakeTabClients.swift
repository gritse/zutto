//
//  FakeTabClients.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// Stands in for what makes an attach's client, in tests: each client is a played
/// session side that records what it was told.
final class FakeTabClients: TabClientMaking {
    /// The clients that were made, by the number of their attach.
    private(set) var clients: [Int: FakeTabClient] = [:]

    /// The attaches that were asked for, in order.
    private(set) var attaches: [TabAttach] = []

    /// The attaches that were forgotten, in order.
    private(set) var forgotten: [Int] = []

    /// Whether the machine says of a closed attach's program that it read everything.
    var endsInOrder = true

    /// Whether the machine takes its time to say so, until the test has it answer
    /// (`answer`), and who waits for that.
    var holdsItsAnswers = false
    private var waiting: [CheckedContinuation<Bool, Never>] = []

    /// How many wait for the machine's answer.
    var awaited: Int {
        waiting.count
    }

    /// The machine answers whoever waits: that the program read everything, or
    /// nothing in time.
    func answer(_ inOrder: Bool) {
        let answered = waiting

        waiting = []

        for asker in answered {
            asker.resume(returning: inOrder)
        }
    }

    func client(for attach: TabAttach) -> any ShellRelaying {
        attaches.append(attach)

        let client = FakeTabClient()

        clients[attach.number] = client

        return client
    }

    func endedInOrder(attach: Int, within time: Duration) async -> Bool {
        guard holdsItsAnswers else {
            return endsInOrder
        }

        return await withCheckedContinuation { waiting.append($0) }
    }

    func forget(attach: Int) {
        forgotten.append(attach)
    }
}

/// The session side of one attach, played: it records what it was told, and a test
/// says how it is lost.
final class FakeTabClient: ShellRelaying {
    /// One thing the client was told.
    enum Call: Equatable {
        case write([UInt8])
        case resize(TerminalSize)
        case restyle
        case attach
        case detach
        case giveBack(Int)
        case close
    }

    let outputs: AsyncStream<RelayOutput>

    /// Everything the client was told, in order.
    private(set) var calls: [Call] = []

    private(set) var loss: SessionLoss?
    private(set) var isClosed = false

    let isRunning = true
    let processes: ShellProcesses? = nil
    let isOnThisMac = false
    let reconnectsWhenLost = true

    private let continuation: AsyncStream<RelayOutput>.Continuation

    init() {
        (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)
    }

    /// Everything that was written to the session, as text.
    var written: String {
        calls.reduce(into: "") { text, call in
            if case .write(let bytes) = call {
                text += String(decoding: bytes, as: UTF8.self)
            }
        }
    }

    /// Hands the tab an output, as its session would.
    func emit(_ output: RelayOutput) {
        continuation.yield(output)
    }

    /// The session goes away without the tab's doing, for this reason.
    func lose(_ loss: SessionLoss) {
        self.loss = loss
        continuation.finish()
    }

    func start(_ start: ShellStart) {}

    func write(_ bytes: ArraySlice<UInt8>) {
        calls.append(.write(Array(bytes)))
    }

    func resize(to size: TerminalSize) {
        calls.append(.resize(size))
    }

    func restyle(_ colors: WindowColors, ifChanged: Bool) {
        calls.append(.restyle)
    }

    func attach() {
        calls.append(.attach)
    }

    func detach() {
        calls.append(.detach)
    }

    func show(_ bytes: [UInt8]) {}

    func clearProgramStatus() {}

    func giveBack(_ bytes: Int) {
        calls.append(.giveBack(bytes))
    }

    func terminate() {}

    func close() {
        calls.append(.close)
        isClosed = true
        continuation.finish()
    }
}
