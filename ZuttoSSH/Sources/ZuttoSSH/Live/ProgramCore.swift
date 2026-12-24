//
//  ProgramCore.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// A program's channel, on the connection's event loop, where everything about it
/// happens in order: it asks the machine to run the command, hands the output on no
/// faster than it is read, follows every write until it left, and says once how the
/// program ended.
final class ProgramCore: ChannelInboundHandler {
    typealias InboundIn = SSHChannelData

    let command: String
    let limits: SSHLimits
    let fate: LinkFate
    let arrivals: Arrivals
    let shared: ProgramShared
    let started: EventLoopPromise<Void>

    var context: ChannelHandlerContext?
    var isStartSettled = false
    var isGivenUp = false
    var isInputClosed = false
    var fault: (any Error)?

    /// How the program ended as the machine said it, and why it was cut off here.
    var status: Int32?
    var signal: String?
    var cutOff: SSHCutOff?

    /// Why it is over, once it is.
    var end: SSHProgramEnd?

    /// When each write that has not left yet was handed over, the oldest first.
    var unsent = CircularBuffer<NIODeadline>()
    var writeWatch: Scheduled<Void>?
    var closeWatch: Scheduled<Void>?
    var drains: [EventLoopPromise<Void>] = []
    var nextAsker = 0
    var askers: [Int: (promise: EventLoopPromise<SSHProgramEnd>, limit: Scheduled<Void>)] = [:]

    init(command: String, limits: SSHLimits, fate: LinkFate, arrivals: Arrivals, shared: ProgramShared, loop: any EventLoop) {
        self.command = command
        self.limits = limits
        self.fate = fate
        self.arrivals = arrivals
        self.shared = shared
        started = loop.makePromise()
    }

    func handlerAdded(context: ChannelHandlerContext) {
        self.context = context

        // The output is read when there is room for it, and may go on after the
        // program's input ended.
        context.channel.setOption(ChannelOptions.autoRead, value: false).whenFailure { _ in }
        context.channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true).whenFailure { _ in }

        arrivals.whenRoom { [channel = context.channel] in
            channel.read()
        }
    }

    func channelActive(context: ChannelHandlerContext) {
        guard !isGivenUp else {
            context.close(promise: nil)

            return
        }

        let asked = context.eventLoop.makePromise(of: Void.self)

        asked.futureResult.assumeIsolated().whenFailure { error in
            self.failStart(error)
        }

        context.triggerUserOutboundEvent(SSHChannelRequestEvent.ExecRequest(command: command, wantReply: true), promise: asked)
        context.read()
        context.fireChannelActive()
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let data = unwrapInboundIn(data)

        guard case .byteBuffer(let bytes) = data.data else {
            return
        }

        switch data.type {
        case .channel: arrivals.append(Array(bytes.readableBytesView))
        case .stdErr: shared.complained(bytes.readableBytesView)
        default: break
        }
    }

    /// More is read once the reader has room for it. `Arrivals` asks again when it
    /// said that it is full.
    func channelReadComplete(context: ChannelHandlerContext) {
        if !arrivals.isFull() {
            context.read()
        }

        context.fireChannelReadComplete()
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        switch event {
        case is ChannelSuccessEvent where !isStartSettled:
            isStartSettled = true
            started.succeed()

        case is ChannelFailureEvent where !isStartSettled:
            failStart(SSHTrouble.commandRefused)

        case let event as SSHChannelRequestEvent.ExitStatus:
            status = Int32(truncatingIfNeeded: event.exitStatus)
            machineSaidTheEnd()

        case let event as SSHChannelRequestEvent.ExitSignal:
            signal = LinkWords.clean(event.signalName)
            machineSaidTheEnd()

        // The output ended. How the program did may still come, so the channel is
        // read on (`channelReadComplete`).
        case ChannelEvent.inputClosed:
            arrivals.finish()

        default:
            context.fireUserInboundEventTriggered(event)
        }
    }

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
        fault = fault ?? error
        failStart(error)
        context.close(promise: nil)
    }

    func channelInactive(context: ChannelHandlerContext) {
        finish()
        context.fireChannelInactive()
    }
}
