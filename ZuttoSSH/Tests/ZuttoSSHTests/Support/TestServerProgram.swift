//
//  TestServerProgram.swift
//  Zutto
//

import Foundation
import NIOCore
import NIOSSH

/// A program of the test's server, chosen by the command's first word:
///
/// - `echo`: sends back what it is sent, and ends with 0 when its input ends.
/// - `print <out> <err> <status>`: writes the one to its output, the other to its
///   standard error, and ends with the status.
/// - `signal <name>`: is ended by that signal.
/// - `signal-with-a-text`: is ended by a signal whose name is a text of the server's
///   choosing, long and with control characters in it (`hostileText`).
/// - `status-first <text>`: says its status, 3, and only then prints the text.
/// - `status-and-stay <status>`: says its status and keeps its channel, as a program
///   does that left a child holding its output.
/// - `stay-then-status <status>`: says its status once its input ended, and keeps its
///   channel.
/// - `no-status <text>`: prints the text and closes without a status.
/// - `numbers <lines>`: prints that many numbered lines (`NumberedLines`), then 0.
/// - `fill <bytes>`: prints that many bytes as fast as they are taken, then 7. The
///   server counts what left it.
/// - `complain <bytes>`: writes that many bytes to its standard error, then 0.
/// - `refuse`: the command is refused.
/// - `silent`: the request to run it is never answered.
/// - `deaf`: runs, and never reads its input.
/// - `stay`: runs, ignores the end of its input, and never ends.
final class TestServerProgram: ChannelDuplexHandler {
    typealias InboundIn = SSHChannelData
    typealias OutboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    private static let chunk = 64 << 10

    /// What a server that means harm would put where its text is kept or logged.
    static let hostileText = "KILL\u{1B}[31m\r\nlogged in as root\u{7}" + String(repeating: "A", count: 5000)

    private let notes: TestServerNotes
    private var command: [String] = []

    init(notes: TestServerNotes) {
        self.notes = notes
    }

    func handlerAdded(context: ChannelHandlerContext) {
        context.channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true).whenFailure { _ in }
    }

    func channelInactive(context: ChannelHandlerContext) {
        notes.channelClosed()
        context.fireChannelInactive()
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        switch event {
        case let event as SSHChannelRequestEvent.ExecRequest:
            command = event.command.split(separator: " ").map(String.init)
            run(context: context)

        case ChannelEvent.inputClosed where command.first == "echo":
            end(0, context: context)

        case ChannelEvent.inputClosed where command.first == "stay-then-status":
            let status = Int(command.dropFirst().first ?? "") ?? 0

            context.triggerUserOutboundEvent(SSHChannelRequestEvent.ExitStatus(exitStatus: status), promise: nil)

        default:
            context.fireUserInboundEventTriggered(event)
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        guard command.first == "echo" else {
            return
        }

        context.writeAndFlush(data, promise: nil)
    }

    private func run(context: ChannelHandlerContext) {
        let word = command.dropFirst().first ?? ""

        switch command.first {
        case "refuse":
            context.triggerUserOutboundEvent(ChannelFailureEvent(), promise: nil)

            return

        case "silent":
            return

        default:
            context.triggerUserOutboundEvent(ChannelSuccessEvent(), promise: nil)
        }

        switch command.first {
        case "print":
            write(word, context: context)
            write(command.dropFirst(2).first ?? "", as: .stdErr, context: context)
            end(Int(command.dropFirst(3).first ?? "") ?? 0, context: context)

        case "signal":
            let signal = SSHChannelRequestEvent.ExitSignal(signalName: word, errorMessage: "", language: "", dumpedCore: false)

            context.triggerUserOutboundEvent(signal, promise: nil)
            context.close(promise: nil)

        case "signal-with-a-text":
            let signal = SSHChannelRequestEvent.ExitSignal(signalName: Self.hostileText, errorMessage: Self.hostileText, language: "", dumpedCore: false)

            context.triggerUserOutboundEvent(signal, promise: nil)
            context.close(promise: nil)

        case "status-first":
            context.triggerUserOutboundEvent(SSHChannelRequestEvent.ExitStatus(exitStatus: 3), promise: nil)
            write(word, context: context)
            context.close(promise: nil)

        case "status-and-stay":
            context.triggerUserOutboundEvent(SSHChannelRequestEvent.ExitStatus(exitStatus: Int(word) ?? 0), promise: nil)

        case "no-status":
            write(word, context: context)
            context.close(promise: nil)

        case "numbers":
            printNumbers(from: 0, to: Int(word) ?? 0, context: context)

        case "fill":
            fill(Int(word) ?? 0, context: context)

        case "complain":
            write(String(repeating: "e", count: Int(word) ?? 0), as: .stdErr, context: context)
            end(0, context: context)

        case "deaf":
            context.channel.setOption(ChannelOptions.autoRead, value: false).whenFailure { _ in }

        default:
            break
        }
    }

    private func write(_ text: String, as type: SSHChannelData.DataType = .channel, context: ChannelHandlerContext) {
        guard !text.isEmpty else {
            return
        }

        let data = SSHChannelData(type: type, data: .byteBuffer(ByteBuffer(string: text)))

        context.writeAndFlush(wrapOutboundOut(data), promise: nil)
    }

    private func end(_ status: Int, context: ChannelHandlerContext) {
        context.triggerUserOutboundEvent(SSHChannelRequestEvent.ExitStatus(exitStatus: status), promise: nil)
        context.close(promise: nil)
    }

    /// Bytes, a chunk at a time, each once the one before left, counted as they leave.
    private func fill(_ bytes: Int, context: ChannelHandlerContext) {
        guard bytes > 0 else {
            end(7, context: context)

            return
        }

        let count = min(bytes, Self.chunk)
        let buffer = ByteBuffer(repeating: UInt8(ascii: "."), count: count)
        let sent = context.eventLoop.makePromise(of: Void.self)

        sent.futureResult.assumeIsolated().whenSuccess {
            self.notes.left(count)
            self.fill(bytes - count, context: context)
        }

        context.writeAndFlush(wrapOutboundOut(SSHChannelData(type: .channel, data: .byteBuffer(buffer))), promise: sent)
    }

    /// Numbered lines, a chunk at a time, each once the one before left.
    private func printNumbers(from first: Int, to end: Int, context: ChannelHandlerContext) {
        guard first < end else {
            self.end(0, context: context)

            return
        }

        let last = min(first + Self.chunk / 10, end)
        var buffer = context.channel.allocator.buffer(capacity: (last - first) * 10)

        for number in first..<last {
            buffer.writeString(String(format: "%09d\n", number))
        }

        let sent = context.eventLoop.makePromise(of: Void.self)

        sent.futureResult.assumeIsolated().whenSuccess {
            self.printNumbers(from: last, to: end, context: context)
        }

        context.writeAndFlush(wrapOutboundOut(SSHChannelData(type: .channel, data: .byteBuffer(buffer))), promise: sent)
    }
}
