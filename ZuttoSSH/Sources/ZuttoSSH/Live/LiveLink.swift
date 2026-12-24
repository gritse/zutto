//
//  LiveLink.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH
internal import NIOTransportServices

/// A connection made with swift-nio-ssh on Network.framework.
final class LiveLink: SSHLink {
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

    /// Connects, checks the machine's host key and logs in.
    static func open(to server: SSHServer, as signer: SSHSigner, limits: SSHLimits) async throws(SSHTrouble) -> LiveLink {
        let loop = NIOTSEventLoopGroup.singleton.next()
        let attempt = LoginAttempt(loop: loop, limits: limits)
        let fate = LinkFate()
        let (events, telling) = AsyncStream.makeStream(of: SSHLinkEvent.self)

        let bootstrap = NIOTSConnectionBootstrap(group: loop)
            .connectTimeout(TimeAmount(limits.connecting))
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
            // nobody waits for the connection then, so it is not handed out.
            guard !Task.isCancelled else {
                throw SSHTrouble.cancelled
            }

            return LiveLink(channel: try await connecting.get(), events: events, fate: fate, limits: limits)
        } catch {
            fate.closeHere()
            connecting.whenSuccess { $0.close(promise: nil) }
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
        let answer = channel.eventLoop.flatSubmit { [channel] in
            guard let front = try? channel.pipeline.syncOperations.context(handlerType: LinkFront.self) else {
                return channel.eventLoop.makeSucceededFuture(false)
            }

            guard let handler = front.handler as? LinkFront else {
                return channel.eventLoop.makeSucceededFuture(false)
            }

            return handler.proof(within: limit, context: front)
        }

        return (try? await answer.get()) ?? false
    }

    func close() {
        fate.closeHere()
        channel.close(promise: nil)
    }
}
