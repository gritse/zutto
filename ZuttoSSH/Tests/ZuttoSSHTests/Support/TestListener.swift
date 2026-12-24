//
//  TestListener.swift
//  Zutto
//

import NIOCore
import NIOTransportServices

/// Something on a port of 127.0.0.1 that takes connections and is no SSH server: it
/// says a text of the test's, or nothing, and may close at once.
final class TestListener: Sendable {
    let port: Int

    private let listener: any Channel

    /// - Parameters:
    ///   - words: What it says to whoever connects.
    ///   - closes: Whether it closes the connection right after.
    init(saying words: String, closes: Bool = false) async throws {
        listener = try await NIOTSListenerBootstrap(group: NIOTSEventLoopGroup.singleton)
            .childChannelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    try channel.pipeline.syncOperations.addHandler(TestListenerGreeting(words: words, closes: closes))
                }
            }
            .bind(host: "127.0.0.1", port: 0)
            .get()

        port = listener.localAddress?.port ?? 0
    }

    func stop() async {
        try? await listener.close()
    }
}

/// Says the listener's words when a connection is there.
final class TestListenerGreeting: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer

    private let words: String
    private let closes: Bool

    init(words: String, closes: Bool) {
        self.words = words
        self.closes = closes
    }

    func channelActive(context: ChannelHandlerContext) {
        if !words.isEmpty {
            context.writeAndFlush(NIOAny(ByteBuffer(string: words)), promise: nil)
        }

        if closes {
            context.close(promise: nil)
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {}

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
        context.close(promise: nil)
    }
}
