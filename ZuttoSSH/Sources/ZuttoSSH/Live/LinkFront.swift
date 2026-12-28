//
//  LinkFront.swift
//  Zutto
//

internal import Network
internal import NIOCore
internal import NIOSSH
internal import NIOTransportServices

/// Stands between the network and the SSH handler, where every byte from the machine
/// passes and the connection's end is seen first: the SSH handler hands neither on.
/// It tells the attempt that the machine took the connection, tells the connection's
/// events, and answers whether the machine still answers. A connection that is given
/// up is asked a last question here, and then has the system send no more of it
/// (`giveUp`); its end is told once the system has reset it.
final class LinkFront: ChannelDuplexHandler {
    typealias InboundIn = ByteBuffer
    typealias OutboundIn = ByteBuffer

    /// How long the last question of a connection that is given up may take to be
    /// handed to the system, which takes it at once unless it holds a great deal
    /// that it could not send.
    private static let lastQuestionLimit = TimeAmount.milliseconds(100)

    /// How long the end of a connection that was given up waits at most for the
    /// system to say that it has reset it, which takes it a millisecond or two, and
    /// how often it looks.
    private static let resetLimit = TimeAmount.milliseconds(200)
    private static let resetLook = TimeAmount.microseconds(500)

    /// The host and port a forwarding is cancelled for to make the machine answer:
    /// one that was never asked for, so the machine refuses, and nothing changes there.
    private static let noForwarding = (host: "localhost", port: 0)

    private let attempt: LoginAttempt
    private let fate: LinkFate
    private let telling: AsyncStream<SSHLinkEvent>.Continuation

    private var isUsable = true
    private var isOver = false
    private var isGivenUp = false
    private var isAskingLast = false

    /// The system's connection of a link that was given up, whose reset the link's
    /// end waits for.
    private var resetting: NWConnection?
    private var nextProof = 0
    private var proofs: [Int: Proof] = [:]

    /// Something the machine was asked, and whoever waits to hear that it answered.
    private struct Proof {
        let promise: EventLoopPromise<Bool>

        /// Whether any byte from the machine is an answer, or its reply alone.
        let takesAnyByte: Bool

        /// When it is given up, unless something arrives before.
        var limit: Scheduled<Void>?

        /// Whether anything arrived since that was set.
        var isHeard = false
    }

    init(attempt: LoginAttempt, fate: LinkFate, telling: AsyncStream<SSHLinkEvent>.Continuation) {
        self.attempt = attempt
        self.fate = fate
        self.telling = telling
    }

    func handlerAdded(context: ChannelHandlerContext) {
        attempt.began(on: context.channel)
    }

    func channelActive(context: ChannelHandlerContext) {
        attempt.connected(on: context.eventLoop)
        context.fireChannelActive()
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        if unwrapInboundIn(data).readableBytes > 0 {
            fate.hears()
            answerProofs(true) { $0.takesAnyByte }

            for id in proofs.keys {
                proofs[id]?.isHeard = true
            }
        }

        context.fireChannelRead(data)
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        switch event {
        case let event as NIOTSNetworkEvents.WaitingForConnectivity:
            attempt.waits(for: event.transientError)

        case let event as NIOTSNetworkEvents.PathChanged:
            attempt.took(event.newPath)

        case let event as NIOTSNetworkEvents.ViabilityUpdate where event.isViable != isUsable:
            isUsable = event.isViable
            telling.yield(isUsable ? .usable : .notUsable)

        default:
            break
        }

        context.fireUserInboundEventTriggered(event)
    }

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
        fate.failed(error)
        context.fireErrorCaught(error)
    }

    /// The connection is over. Why is decided before the programs on it are told,
    /// which the SSH handler does next, so that each of them can say it.
    func channelInactive(context: ChannelHandlerContext) {
        let end = fate.finish()

        isOver = true
        attempt.ended(end)
        context.fireChannelInactive()

        answerProofs(false)

        // A connection that was given up is over once the system has reset it, a
        // moment after it was told to: whoever waits for the end before it lets the
        // app be halted waits for the reset too.
        guard let resetting else {
            tell(end)

            return
        }

        tell(end, onceReset: resetting, on: context.eventLoop, until: .now() + Self.resetLimit)
    }

    private func tell(_ end: SSHLinkEnd) {
        telling.yield(.ended(end))
        telling.finish()
    }

    private func tell(_ end: SSHLinkEnd, onceReset connection: NWConnection, on loop: any EventLoop, until limit: NIODeadline) {
        guard connection.state != .cancelled, NIODeadline.now() < limit else {
            tell(end)

            return
        }

        loop.assumeIsolated().scheduleTask(in: Self.resetLook) {
            self.tell(end, onceReset: connection, on: loop, until: limit)
        }
    }

    /// Whether anything arrives from the machine within the limit, from now on.
    func proof(within limit: Duration, context: ChannelHandlerContext) -> EventLoopFuture<Bool> {
        ask(takesAnyByte: true, silence: limit, until: .now() + TimeAmount(limit), context: context)
    }

    /// Whether the machine's own reply arrives, which it makes only once it read everything
    /// before the question: as long as no silence is longer, and within the limit.
    func reply(silence: Duration, within limit: Duration, context: ChannelHandlerContext) -> EventLoopFuture<Bool> {
        ask(takesAnyByte: false, silence: silence, until: .now() + TimeAmount(limit), context: context)
    }

    /// Asks the machine something it has to answer: to cancel a forwarding it never had, which
    /// takes no channel and which the SSH handler holds back by itself while keys are
    /// exchanged. A machine refuses that, which is its reply.
    private func ask(takesAnyByte: Bool, silence: Duration, until end: NIODeadline, context: ChannelHandlerContext) -> EventLoopFuture<Bool> {
        guard !isOver, let ssh = try? context.pipeline.syncOperations.handler(type: NIOSSHHandler.self) else {
            return context.eventLoop.makeSucceededFuture(false)
        }

        let id = nextProof
        let promise = context.eventLoop.makePromise(of: Bool.self)

        nextProof += 1
        proofs[id] = Proof(promise: promise, takesAnyByte: takesAnyByte)
        listen(for: id, silence: TimeAmount(silence), until: end, on: context.eventLoop)

        let reply = context.eventLoop.makePromise(of: GlobalRequest.TCPForwardingResponse?.self)

        // The library hands each question its own reply, in the order they were asked, also
        // beside questions nobody waits for.
        reply.futureResult.assumeIsolated().whenComplete { result in
            self.answer(id, Self.isReply(result))
        }

        ssh.sendTCPForwardingRequest(.cancel(host: Self.noForwarding.host, port: Self.noForwarding.port), promise: reply)

        return promise.futureResult
    }

    /// Gives a question up after a silence, or at the end. Something that arrived meanwhile has
    /// it listen on.
    private func listen(for id: Int, silence: TimeAmount, until end: NIODeadline, on loop: any EventLoop) {
        proofs[id]?.isHeard = false

        proofs[id]?.limit = loop.assumeIsolated().scheduleTask(deadline: min(.now() + silence, end)) {
            guard self.proofs[id]?.isHeard == true, NIODeadline.now() < end else {
                self.answer(id, false)

                return
            }

            self.listen(for: id, silence: silence, until: end, on: loop)
        }
    }

    /// Whether the machine said something to the question: that it refuses it is a failure to
    /// the library. Any other failure is that the question or the connection went.
    private static func isReply(_ result: Result<GlobalRequest.TCPForwardingResponse?, any Error>) -> Bool {
        switch result {
        case .success: true
        case .failure(let error): (error as? NIOSSHError)?.type == .globalRequestRefused
        }
    }

    private func answer(_ id: Int, _ answer: Bool) {
        guard let proof = proofs.removeValue(forKey: id) else {
            return
        }

        proof.limit?.cancel()
        proof.promise.succeed(answer)
    }

    /// Gives the connection up: the system sends no more of it (`LinkWire.abort`).
    ///
    /// The machine is first asked what a proof asks, behind everything that was sent,
    /// and the connection ends once the system took the question, which is at once. It
    /// is for a machine whose system took what was sent while its SSH server stood
    /// still: this side cannot take that back, but OpenSSH, reading all of it when it
    /// runs on, ends at a question it cannot answer on a connection that was reset,
    /// before it hands a program what came before the question
    /// (`GivenUpLinkTests`). Where no network carries anything, the question is thrown
    /// away with the rest.
    func giveUp(context: ChannelHandlerContext) {
        guard !isOver, !isGivenUp else {
            return
        }

        isGivenUp = true

        let channel = context.channel

        guard let ssh = try? context.pipeline.syncOperations.handler(type: NIOSSHHandler.self) else {
            reset(channel)

            return
        }

        isAskingLast = true
        ssh.sendTCPForwardingRequest(.cancel(host: Self.noForwarding.host, port: Self.noForwarding.port), promise: nil)

        // The SSH handler wrote nothing: it holds a question back while keys are
        // exchanged, and nothing is left to wait for.
        guard !isAskingLast else {
            isAskingLast = false
            reset(channel)

            return
        }

        context.eventLoop.assumeIsolated().scheduleTask(in: Self.lastQuestionLimit) {
            self.reset(channel)
        }
    }

    /// What the SSH handler writes passes here on its way to the network. The last
    /// question of a connection that is given up ends the connection once the system
    /// took it, or could not.
    func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        guard isAskingLast else {
            context.write(data, promise: promise)

            return
        }

        isAskingLast = false

        let taken = promise ?? context.eventLoop.makePromise(of: Void.self)

        taken.futureResult.assumeIsolated().whenComplete { [channel = context.channel] _ in
            self.reset(channel)
        }

        context.write(data, promise: taken)
    }

    /// Has the system reset the connection, and keeps it to tell the end by.
    private func reset(_ channel: any Channel) {
        resetting = LinkWire.connection(of: channel) ?? resetting
        LinkWire.abort(channel)
    }

    private func answerProofs(_ answer: Bool, where isMeant: (Proof) -> Bool = { _ in true }) {
        guard !proofs.isEmpty else {
            return
        }

        for (id, proof) in proofs where isMeant(proof) {
            self.answer(id, answer)
        }
    }
}
