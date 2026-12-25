//
//  LinkBack.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// Stands behind the SSH handler, where that says how the login went and what it could
/// not read or do. The SSH handler closes nothing for an error of its own, so this
/// does: after one, the connection is not usable. An error that is the answer to the
/// login ends the connection as the attempt has it; after one on a connection that
/// was logged in, nothing more of it is sent.
final class LinkBack: ChannelInboundHandler {
    typealias InboundIn = Any

    private let attempt: LoginAttempt
    private let fate: LinkFate

    init(attempt: LoginAttempt, fate: LinkFate) {
        self.attempt = attempt
        self.fate = fate
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if event is UserAuthSuccessEvent {
            attempt.succeed()
        }

        context.fireUserInboundEventTriggered(event)
    }

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
        fate.failed(error)

        if !attempt.fail(attempt.trouble(of: error)) {
            LinkWire.abort(context.channel)
        }
    }
}
