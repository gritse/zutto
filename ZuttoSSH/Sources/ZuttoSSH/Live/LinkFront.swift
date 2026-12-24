//
//  LinkFront.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH
internal import NIOTransportServices

/// Stands between the network and the SSH handler, where every byte from the machine
/// passes and the connection's end is seen first: the SSH handler hands neither on.
/// It tells the attempt that the machine took the connection, tells the connection's
/// events, and answers whether the machine still answers.
final class LinkFront: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer

    /// The host and port a forwarding is cancelled for to make the machine answer:
    /// one that was never asked for, so the machine refuses, and nothing changes there.
    private static let noForwarding = (host: "localhost", port: 0)

    private let attempt: LoginAttempt
    private let fate: LinkFate
    private let telling: AsyncStream<SSHLinkEvent>.Continuation

    private var isUsable = true
    private var isOver = false
    private var nextProof = 0
    private var proofs: [Int: (promise: EventLoopPromise<Bool>, limit: Scheduled<Void>)] = [:]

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
            answerProofs(true)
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
        telling.yield(.ended(end))
        telling.finish()
    }

    /// Whether anything arrives from the machine within the limit, from now on. It is
    /// asked something it has to answer: to cancel a forwarding it never had, which
    /// takes no channel and which the SSH handler holds back by itself while keys are
    /// exchanged.
    func proof(within limit: Duration, context: ChannelHandlerContext) -> EventLoopFuture<Bool> {
        guard !isOver, let ssh = try? context.pipeline.syncOperations.handler(type: NIOSSHHandler.self) else {
            return context.eventLoop.makeSucceededFuture(false)
        }

        let id = nextProof
        let promise = context.eventLoop.makePromise(of: Bool.self)

        let tooLate = context.eventLoop.assumeIsolated().scheduleTask(in: TimeAmount(limit)) {
            guard let proof = self.proofs.removeValue(forKey: id) else {
                return
            }

            proof.promise.succeed(false)
        }

        nextProof += 1
        proofs[id] = (promise, tooLate)

        ssh.sendTCPForwardingRequest(.cancel(host: Self.noForwarding.host, port: Self.noForwarding.port), promise: nil)

        return promise.futureResult
    }

    private func answerProofs(_ answer: Bool) {
        guard !proofs.isEmpty else {
            return
        }

        let waiting = proofs.values

        proofs = [:]

        for proof in waiting {
            proof.limit.cancel()
            proof.promise.succeed(answer)
        }
    }
}
