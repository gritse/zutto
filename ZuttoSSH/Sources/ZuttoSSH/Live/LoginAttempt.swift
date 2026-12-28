//
//  LoginAttempt.swift
//  Zutto
//

internal import dnssd
internal import Network
internal import NIOCore
internal import NIOSSH
internal import Synchronization

/// The one answer to an attempt to connect and log in: it worked, or the first thing
/// that kept it from working. What comes after the first only follows from it. Whatever
/// the answer, a failed attempt's connection is ended with it: in order when it ended
/// at an answer, as a refusal, and otherwise given up, so that nothing more of it is
/// sent and a login nobody waits for is not taken by the machine later.
final class LoginAttempt: Sendable {
    private struct Known {
        var isSettled = false
        var isConnected = false
        var sawHostKey = false
        var isSigning = false
        var waitedFor: NWError?
        var isPathUnsatisfied = false
        var isLocalNetworkDenied = false
        var channel: (any Channel)?
        var loginLimit: Scheduled<Void>?
    }

    private let promise: EventLoopPromise<Void>
    private let limits: SSHLimits
    private let known = Mutex(Known())

    init(loop: any EventLoop, limits: SSHLimits) {
        promise = loop.makePromise()
        self.limits = limits
    }

    var done: EventLoopFuture<Void> {
        promise.futureResult
    }

    /// The connection being made, so that an attempt that failed can end it before it
    /// is there.
    func began(on channel: any Channel) {
        let isOver = known.withLock { known in
            known.channel = channel

            return known.isSettled
        }

        if isOver {
            abort(channel)
        }
    }

    /// The machine took the connection: from now on the login has its own limit.
    func connected(on loop: any EventLoop) {
        let limit = loop.scheduleTask(in: TimeAmount(limits.login)) {
            _ = self.fail(.tooSlow)
        }

        let isOver = known.withLock { known in
            known.isConnected = true
            known.loginLimit = limit

            return known.isSettled
        }

        if isOver {
            limit.cancel()
        }
    }

    /// Whether the machine took the connection.
    var isConnected: Bool {
        known.withLock { $0.isConnected }
    }

    /// The machine showed a host key, so what it speaks is SSH.
    func sawHostKey() {
        known.withLock { $0.sawHostKey = true }
    }

    /// The key is being offered: the SSH library has it sign now, and says nothing
    /// more until the machine answered the login.
    func offersKey() {
        known.withLock { $0.isSigning = true }
    }

    /// The system's network changed under the attempt.
    func took(_ path: NWPath) {
        known.withLock { known in
            known.isPathUnsatisfied = path.status != .satisfied
            known.isLocalNetworkDenied = path.unsatisfiedReason == .localNetworkDenied
        }
    }

    /// The system waits for a way to the machine and says why. It does not give up
    /// by itself while there may still be one, so this is its only word on why; but a
    /// port that is closed, and a name nobody knows, will not change by waiting.
    func waits(for error: NWError) {
        known.withLock { $0.waitedFor = error }

        switch error {
        case .posix(.ECONNREFUSED):
            fail(.refused)

        case .dns(let code) where Self.saysNoSuchName(code):
            fail(troubleBeforeConnection(nil))

        default:
            break
        }
    }

    /// Why no connection was made: the system's refusal of the local network when it
    /// says exactly that, no network at all, then what it last waited for, then the
    /// error the attempt ended with. A network that has no way to the machine
    /// (`ENETUNREACH`), as to one behind a VPN that is off, is no phone that is offline: the
    /// system says so of its path when it is.
    func troubleBeforeConnection(_ error: (any Error)?) -> SSHTrouble {
        let (waitedFor, isPathUnsatisfied, isLocalNetworkDenied) = known.withLock {
            ($0.waitedFor, $0.isPathUnsatisfied, $0.isLocalNetworkDenied)
        }

        if isLocalNetworkDenied {
            return .localNetworkDenied
        }

        if isPathUnsatisfied {
            return .offline
        }

        switch waitedFor ?? (error as? NWError) {
        case .posix(.ECONNREFUSED): return .refused
        case .posix(.ENETDOWN): return .offline
        case .dns(let code) where Self.saysNoSuchName(code): return .unknownName
        default: return .noAnswer
        }
    }

    /// The attempt's connection is over. One that was never made ended for the reason
    /// no connection was made; one that the machine took ended as a connection does.
    func ended(_ end: SSHLinkEnd) {
        fail(isConnected ? .ended(end) : troubleBeforeConnection(nil))
    }

    /// What the SSH library says when what arrived is not SSH's opening.
    private static let notSSH: [NIOSSHError.ErrorType] = [
        .unsupportedVersion, .protocolViolation, .invalidSSHMessage, .invalidPacketFormat, .unknownPacketType,
    ]

    /// What an error on the attempt's connection means while it is not logged in
    /// yet: before the machine took the connection, why none was made; then what the
    /// SSH library could not read or agree on; and, from when the key is offered, an
    /// error that is neither the library's, the network's nor the channel's is the
    /// key's own, which could not sign: nothing else is done then that can fail.
    func trouble(of error: any Error) -> SSHTrouble {
        if let trouble = error as? SSHTrouble {
            return trouble
        }

        let (isConnected, sawHostKey, isSigning) = known.withLock { ($0.isConnected, $0.sawHostKey, $0.isSigning) }

        guard isConnected else {
            return troubleBeforeConnection(error)
        }

        switch error {
        case let error as NIOSSHError where error.type == .keyExchangeNegotiationFailure:
            return .nothingInCommon

        case let error as NIOSSHError where !sawHostKey && Self.notSSH.contains(error.type):
            return .notSSH

        case is NIOSSHError, is NWError, is ChannelError:
            return .ended(.broke(LinkWords.words(for: error)))

        default:
            return isSigning ? .keyCannotSign : .ended(.broke(LinkWords.words(for: error)))
        }
    }

    func succeed() {
        _ = settle { promise.succeed() }
    }

    /// - Returns: Whether this was the attempt's answer, and so ended its connection.
    @discardableResult
    func fail(_ trouble: SSHTrouble) -> Bool {
        let settled = settle { promise.fail(trouble) }

        guard settled.isFirst else {
            return false
        }

        guard let channel = settled.channel else {
            return true
        }

        if Self.endedAtAnAnswer(trouble) {
            channel.close(promise: nil)
        } else {
            abort(channel)
        }

        return true
    }

    /// Whether the attempt ended at an answer, the machine's own or this side's key's
    /// that it does not sign, so that nothing of it is left unanswered and its
    /// connection ends in order. Anything else is an attempt given up: for want of an
    /// answer, by whoever asked, or with its connection.
    private static func endedAtAnAnswer(_ trouble: SSHTrouble) -> Bool {
        switch trouble {
        case .refused, .notSSH, .nothingInCommon, .unknownHostKey, .otherHostKey, .loginRefused, .keyCannotSign:
            true

        case .offline, .localNetworkDenied, .unknownName, .noAnswer, .tooSlow, .ended, .cancelled:
            false

        // A program's troubles, which no attempt has.
        case .channelRefused, .commandRefused, .programNotStarted:
            false
        }
    }

    /// Ends the attempt's connection on its event loop, from any thread.
    private func abort(_ channel: any Channel) {
        channel.eventLoop.execute {
            LinkWire.abort(channel)
        }
    }

    /// - Returns: Whether this was the first answer, and then the attempt's
    ///   connection, if it has one yet.
    private func settle(_ how: () -> Void) -> (isFirst: Bool, channel: (any Channel)?) {
        let first = known.withLock { known -> (channel: (any Channel)?, limit: Scheduled<Void>?)? in
            guard !known.isSettled else {
                return nil
            }

            known.isSettled = true

            return (known.channel, known.loginLimit)
        }

        guard let first else {
            return (false, nil)
        }

        first.limit?.cancel()
        how()

        return (true, first.channel)
    }

    private static func saysNoSuchName(_ code: DNSServiceErrorType) -> Bool {
        code == DNSServiceErrorType(kDNSServiceErr_NoSuchRecord) || code == DNSServiceErrorType(kDNSServiceErr_NoSuchName)
    }
}
