//
//  TestServerErrors.swift
//  Zutto
//

import NIOCore

/// Ends a connection of the test's server on which something went wrong.
final class TestServerErrors: ChannelInboundHandler {
    typealias InboundIn = Any

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
        context.close(promise: nil)
    }
}
