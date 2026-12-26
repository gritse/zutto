//
//  PlayedSSH.swift
//  ZuttoEngine
//

#if DEBUG

internal import Synchronization
internal import ZuttoSSH

/// The machines of a made-up store, as the engine reaches them: each answers a login
/// as it was told, by its host, and hands out a played link (`FakeSSHLink`). No
/// network is touched.
///
/// As for real, no login is asked of a machine whose host key is not the kept one:
/// a machine that shows a key where none is kept, or another than the kept one, is
/// answered so before anything else.
///
/// A machine that fails answers so only as often as somebody asks for it (`answers`):
/// the tries the engine makes again by itself wait, until a person tries (`wake`).
/// So a store that is only looked at does no work.
nonisolated final class PlayedSSH: SSHConnecting {
    /// What a machine does with a login.
    enum Login: Equatable, Sendable {
        case takes
        case holds
        case fails(SSHTrouble)
    }

    /// One machine, as it is reached.
    struct Host: Sendable {
        /// The host key it shows.
        var hostKey: SSHHostKey

        var login = Login.takes

        /// How many more logins that fail are answered before the rest wait.
        var answers = 1

        /// Prepares each link that is made to the machine, before it is handed out.
        var prepare: @Sendable (FakeSSHLink) -> Void = { _ in }
    }

    private struct Held {
        let number: Int
        let host: String
        let server: SSHServer
        let continuation: CheckedContinuation<Result<FakeSSHLink, SSHTrouble>, Never>
    }

    private struct Play {
        var hosts: [String: Host] = [:]
        var held: [Held] = []
        var cancelled: Set<Int> = []
        var asked = 0
        var links: [String: [FakeSSHLink]] = [:]
    }

    private let play = Mutex(Play())

    /// The machine at a host, as it answers now.
    subscript(host: String) -> Host? {
        get {
            play.withLock { $0.hosts[host] }
        }

        set {
            play.withLock { $0.hosts[host] = newValue }
        }
    }

    /// How many logins were asked, of all machines.
    var asked: Int {
        play.withLock { $0.asked }
    }

    /// How many logins wait for an answer.
    var held: Int {
        play.withLock { $0.held.count }
    }

    /// The link to a machine that was made last and has not ended.
    func link(to host: String) -> FakeSSHLink? {
        play.withLock { $0.links[host]?.last { !$0.isClosed } }
    }

    /// A link to a machine that is there before anyone asked for it, as the one a
    /// store's first picture begins with.
    func linkNow(to host: String) -> FakeSSHLink {
        let link = FakeSSHLink()

        let prepare = play.withLock { play in
            play.links[host, default: []].append(link)

            return play.hosts[host]?.prepare
        }

        prepare?(link)

        return link
    }

    /// Somebody asks for the machine at a host themselves: a login that waits is
    /// answered as the machine answers now, and the next one that fails is answered
    /// too.
    func wake(_ host: String) {
        let answered: [(Held, Result<FakeSSHLink, SSHTrouble>)] = play.withLock { play in
            guard var known = play.hosts[host] else {
                return []
            }

            known.answers = max(known.answers, 1)

            var answered: [(Held, Result<FakeSSHLink, SSHTrouble>)] = []
            var waiting: [Held] = []

            for held in play.held {
                guard held.host == host, let answer = Self.answer(held.server, by: &known) else {
                    waiting.append(held)

                    continue
                }

                answered.append((held, answer))
            }

            play.held = waiting
            play.hosts[host] = known

            for case (_, .success(let link)) in answered {
                play.links[host, default: []].append(link)
            }

            return answered
        }

        let prepare = self[host]?.prepare

        for (held, answer) in answered {
            if case .success(let link) = answer {
                prepare?(link)
            }

            held.continuation.resume(returning: answer)
        }
    }

    func link(to server: SSHServer, as signer: SSHSigner, limits: SSHLimits) async throws(SSHTrouble) -> any SSHLink {
        let host = server.host

        let number = play.withLock { play in
            play.asked += 1

            return play.asked
        }

        let answer = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Result<FakeSSHLink, SSHTrouble>, Never>) in
                let answer: Result<FakeSSHLink, SSHTrouble>? = play.withLock { play in
                    if play.cancelled.contains(number) {
                        return .failure(.cancelled)
                    }

                    guard var known = play.hosts[host] else {
                        return .failure(.unknownName)
                    }

                    let answer = Self.answer(server, by: &known)

                    play.hosts[host] = known

                    guard let answer else {
                        play.held.append(Held(number: number, host: host, server: server, continuation: continuation))

                        return nil
                    }

                    if case .success(let link) = answer {
                        play.links[host, default: []].append(link)
                    }

                    return answer
                }

                if let answer {
                    continuation.resume(returning: answer)
                }
            }
        } onCancel: {
            let held = play.withLock { play in
                play.cancelled.insert(number)

                return play.held.firstIndex { $0.number == number }.map { play.held.remove(at: $0) }
            }

            // As over the network, a try that was cancelled says so a moment later,
            // not before whoever cancelled it goes on.
            if let held {
                Task.detached {
                    held.continuation.resume(returning: .failure(.cancelled))
                }
            }
        }

        switch answer {
        case .success(let link):
            self[host]?.prepare(link)

            return link

        case .failure(let trouble):
            throw trouble
        }
    }

    /// What a machine answers a login with now, or `nil` for one that waits.
    private static func answer(_ server: SSHServer, by host: inout Host) -> Result<FakeSSHLink, SSHTrouble>? {
        let trouble: SSHTrouble

        // A machine that does not answer shows no key either.
        if host.login == .holds {
            return nil
        }

        if server.hostKey == nil {
            trouble = .unknownHostKey(host.hostKey)
        } else if let kept = server.hostKey, kept != host.hostKey {
            trouble = .otherHostKey(shown: host.hostKey, kept: kept)
        } else {
            switch host.login {
            case .takes, .holds:
                return .success(FakeSSHLink())

            case .fails(let failure):
                trouble = failure
            }
        }

        guard host.answers > 0 else {
            return nil
        }

        host.answers -= 1

        return .failure(trouble)
    }
}

#endif
