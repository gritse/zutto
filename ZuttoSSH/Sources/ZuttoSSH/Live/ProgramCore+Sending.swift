//
//  ProgramCore+Sending.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// What is sent to a program: every write is followed until it left, or failed.
extension ProgramCore {
    func send(_ bytes: [UInt8]) {
        guard let context, end == nil, !isInputClosed else {
            return
        }

        var buffer = context.channel.allocator.buffer(capacity: bytes.count)

        buffer.writeBytes(bytes)

        let left = context.eventLoop.makePromise(of: Void.self)

        left.futureResult.assumeIsolated().whenComplete { result in
            self.wrote(result)
        }

        unsent.append(.now())
        watchWrites()

        context.writeAndFlush(NIOAny(SSHChannelData(type: .channel, data: .byteBuffer(buffer))), promise: left)
    }

    func wrote(_ result: Result<Void, any Error>) {
        _ = unsent.popFirst()

        if unsent.isEmpty {
            writeWatch?.cancel()
            writeWatch = nil
            answerDrains()
        }

        guard case .failure(let error) = result, let context else {
            return
        }

        // A channel that is closing fails what it had not sent, and that is no news.
        // Whether this is one is known once what is happening now is over: a write
        // that failed on a channel that lives on left a hole in the program's input.
        context.eventLoop.assumeIsolated().execute {
            self.cut(.writeFailed(LinkWords.words(for: error)))
        }
    }

    func watchWrites() {
        guard writeWatch == nil, let oldest = unsent.first, let context else {
            return
        }

        writeWatch = context.eventLoop.assumeIsolated().scheduleTask(deadline: oldest + TimeAmount(limits.write)) {
            self.writeWatch = nil

            guard let oldest = self.unsent.first else {
                return
            }

            if NIODeadline.now() >= oldest + TimeAmount(self.limits.write) {
                self.cut(.writeStuck)
            } else {
                self.watchWrites()
            }
        }
    }

    /// Ends the program here, for a reason of this side's. It does not wait for the
    /// machine to close the channel, which a machine that reads nothing never does.
    func cut(_ why: SSHCutOff) {
        guard end == nil else {
            return
        }

        cutOff = why
        finish()
    }

    func whenDrained() -> EventLoopFuture<Void> {
        guard let context, end == nil, !unsent.isEmpty else {
            return started.futureResult.eventLoop.makeSucceededVoidFuture()
        }

        let drained = context.eventLoop.makePromise(of: Void.self)

        drains.append(drained)

        return drained.futureResult
    }

    func answerDrains() {
        let waiting = drains

        drains = []

        for drained in waiting {
            drained.succeed()
        }
    }
}
