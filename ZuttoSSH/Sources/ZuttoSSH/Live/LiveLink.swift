//
//  LiveLink.swift
//  Zutto
//

internal import Dispatch
internal import NIOCore
internal import NIOSSH
internal import NIOTransportServices

/// A connection made with swift-nio-ssh on Network.framework.
final class LiveLink: SSHLink {
    /// How long `abortNow()` waits at most for the system to reset the connection,
    /// which takes it a millisecond or two.
    private static let resetLimit = DispatchTimeInterval.milliseconds(200)

    let events: AsyncStream<SSHLinkEvent>

    private let channel: any Channel
    private let fate: LinkFate
    private let limits: SSHLimits

    private init(channel: any Channel, events: AsyncStream<SSHLinkEvent>, fate: LinkFate, limits: SSHLimits) {
        self.channel = channel
        self.events = events
        self.fate = fate
        self.limits = limits
    }

    deinit {
        close()
    }

    var heard: ContinuousClock.Instant {
        fate.heard
    }

    /// Connects, checks the machine's host key and logs in.
    static func open(to server: SSHServer, as signer: SSHSigner, limits: SSHLimits) async throws(SSHTrouble) -> LiveLink {
        let loop = NIOTSEventLoopGroup.singleton.next()
        let attempt = LoginAttempt(loop: loop, limits: limits)
        let fate = LinkFate()
        let (events, telling) = AsyncStream.makeStream(of: SSHLinkEvent.self)

        // Small writes leave at once, as OpenSSH has them for a session somebody
        // types into: a key is not held until the one before it was acknowledged,
        // nor is the last question of a connection that is given up, which would be
        // thrown away with the reset behind it.
        let bootstrap = NIOTSConnectionBootstrap(group: loop)
            .connectTimeout(TimeAmount(limits.connecting))
            .channelOption(.tcpOption(.tcp_nodelay), value: 1)
            .channelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    let configuration = SSHClientConfiguration(
                        userAuthDelegate: KeyOffer(user: server.user, signer: signer, attempt: attempt),
                        serverAuthDelegate: HostKeyCheck(kept: server.hostKey, attempt: attempt)
                    )

                    let ssh = NIOSSHHandler(role: .client(configuration), allocator: channel.allocator, inboundChildChannelInitializer: nil)

                    try channel.pipeline.syncOperations.addHandlers([
                        LinkFront(attempt: attempt, fate: fate, telling: telling),
                        ssh,
                        LinkBack(attempt: attempt, fate: fate),
                    ])
                }
            }

        let connecting = bootstrap.connect(host: server.host, port: server.port)

        connecting.whenFailure { error in
            attempt.fail(attempt.troubleBeforeConnection(error))
        }

        do {
            // Whoever asked and went away ends the attempt, and its connection with it.
            try await withTaskCancellationHandler {
                try await attempt.done.get()
            } onCancel: {
                attempt.fail(.cancelled)
            }

            // The login may have been done a moment before the task was cancelled:
            // nobody waits for the connection then, so it is given up, not handed out.
            guard !Task.isCancelled else {
                fate.giveUp()
                connecting.whenSuccess { LinkWire.abort($0) }

                throw SSHTrouble.cancelled
            }

            return LiveLink(channel: try await connecting.get(), events: events, fate: fate, limits: limits)
        } catch {
            // An attempt that failed has ended its connection, as its trouble says.
            telling.finish()

            throw (error as? SSHTrouble) ?? .ended(.broke(LinkWords.words(for: error)))
        }
    }

    func run(_ command: String, within limit: Duration) async throws(SSHTrouble) -> any SSHProgram {
        let starting = channel.eventLoop.flatSubmit { [channel, fate, limits] in
            ProgramCore.start(command, on: channel, fate: fate, limits: limits, within: limit)
        }

        let program: LiveProgram

        do {
            program = try await starting.get()
        } catch {
            throw (error as? SSHTrouble) ?? .ended(fate.end ?? .broke(LinkWords.words(for: error)))
        }

        // Nobody waits for a program whose asker went away: it is closed again, and
        // not left running on the machine.
        guard !Task.isCancelled else {
            program.close()

            throw .cancelled
        }

        return program
    }

    func proves(within limit: Duration) async -> Bool {
        await ask { $0.proof(within: limit, context: $1) }
    }

    func answers(silence: Duration, within limit: Duration) async -> Bool {
        await ask { $0.reply(silence: silence, within: limit, context: $1) }
    }

    private func ask(_ question: @escaping @Sendable (LinkFront, ChannelHandlerContext) -> EventLoopFuture<Bool>) async -> Bool {
        let answer = channel.eventLoop.flatSubmit { [channel] in
            guard let front = try? channel.pipeline.syncOperations.context(handlerType: LinkFront.self) else {
                return channel.eventLoop.makeSucceededFuture(false)
            }

            guard let handler = front.handler as? LinkFront else {
                return channel.eventLoop.makeSucceededFuture(false)
            }

            return question(handler, front)
        }

        return (try? await answer.get()) ?? false
    }

    /// A link that was given up is being ended already, and not in order: a close
    /// behind that, as of a link nobody holds any more, would end it in order first.
    func close() {
        fate.closeHere()

        guard !fate.isGivenUp else {
            return
        }

        channel.close(promise: nil)
    }

    func abort() {
        fate.giveUp()

        channel.eventLoop.execute { [channel] in
            // A connection that is over already has no handler left to ask.
            guard
                let front = try? channel.pipeline.syncOperations.context(handlerType: LinkFront.self),
                let handler = front.handler as? LinkFront
            else {
                LinkWire.abort(channel)

                return
            }

            handler.giveUp(context: front)
        }
    }

    func abortNow() {
        fate.giveUp()

        guard !channel.eventLoop.inEventLoop else {
            LinkWire.abort(channel)

            return
        }

        LinkWire.abortAndWait(channel, within: Self.resetLimit)
    }
}
