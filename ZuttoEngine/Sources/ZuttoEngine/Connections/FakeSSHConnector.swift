//
//  FakeSSHConnector.swift
//  ZuttoEngine
//

internal import Synchronization
internal import ZuttoSSH

/// Plays the machines: it answers each login as it was told, or holds it until it is
/// told, and hands out connections a test plays (`FakeSSHLink`). No network is
/// touched.
nonisolated final class FakeSSHConnector: SSHConnecting {
    enum Answer: Sendable {
        case loggedIn
        case trouble(SSHTrouble)
    }

    private struct Held {
        let number: Int
        let continuation: CheckedContinuation<Answer, Never>
    }

    private struct Play {
        var rule: (@Sendable (SSHServer) -> Answer?)?
        var answers: [Answer] = []
        var asked: [SSHServer] = []
        var keys: [String] = []
        var held: [Held] = []
        var cancelled: Set<Int> = []
        var links: [FakeSSHLink] = []
        var holdsTheEndOfLinks = false

        /// What plays each program that runs on a connection handed out, by the
        /// server it is on and the line it was run with.
        var playing: (@Sendable (SSHServer, String, FakeSSHProgram) -> Void)?
    }

    private let play = Mutex(Play())

    /// - Parameter rule: What a login to a server answers; `nil` for one that is held.
    ///   Without a rule every login is held, but for the answers that wait for one.
    init(rule: (@Sendable (SSHServer) -> Answer?)? = nil) {
        play.withLock { $0.rule = rule }
    }

    /// Every login that was asked, in order.
    var asked: [SSHServer] {
        play.withLock { $0.asked }
    }

    /// The public key each login was asked with, in order.
    var keys: [String] {
        play.withLock { $0.keys }
    }

    /// How many logins are held now.
    var held: Int {
        play.withLock { $0.held.count }
    }

    /// The connections that were handed out, in order.
    var links: [FakeSSHLink] {
        play.withLock { $0.links }
    }

    /// How many of them are not closed.
    var open: Int {
        links.count { !$0.isClosed }
    }

    /// From now on a connection that is handed out does not end when it is closed
    /// until the test says so (`FakeSSHLink.end()`), as a close that has not left the
    /// phone yet.
    func holdTheEndOfLinks() {
        play.withLock { $0.holdsTheEndOfLinks = true }
    }

    /// Has every program played that runs on a connection handed out from now on:
    /// for a test whose machines have a program that answers, as their agents. It is
    /// handed the server the connection is to, the line the program was run with, and
    /// the program as it starts.
    func play(_ playing: @escaping @Sendable (SSHServer, String, FakeSSHProgram) -> Void) {
        play.withLock { $0.playing = playing }
    }

    /// Answers for the logins that are asked next, one each, before any rule.
    func willAnswer(_ answers: Answer...) {
        play.withLock { $0.answers += answers }
    }

    /// Answers the login that is held longest, or the next one that is asked when none
    /// is held: a login is asked a moment after the store was told to make it.
    func answer(_ answer: Answer) {
        let held: Held? = play.withLock { play in
            guard !play.held.isEmpty else {
                play.answers.append(answer)

                return nil
            }

            return play.held.removeFirst()
        }

        held?.continuation.resume(returning: answer)
    }

    /// Answers the login that was asked last of those that are held, if any is.
    func answerNewest(_ answer: Answer) {
        let held = play.withLock { $0.held.popLast() }

        held?.continuation.resume(returning: answer)
    }

    func link(to server: SSHServer, as signer: SSHSigner, limits: SSHLimits) async throws(SSHTrouble) -> any SSHLink {
        let number = play.withLock { play in
            play.asked.append(server)
            play.keys.append(signer.publicKey)

            return play.asked.count
        }

        let answer = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Answer, Never>) in
                let answer: Answer? = play.withLock { play in
                    if play.cancelled.contains(number) {
                        return .trouble(.cancelled)
                    }

                    if !play.answers.isEmpty {
                        return play.answers.removeFirst()
                    }

                    if let answer = play.rule?(server) {
                        return answer
                    }

                    play.held.append(Held(number: number, continuation: continuation))

                    return nil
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
                    held.continuation.resume(returning: .trouble(.cancelled))
                }
            }
        }

        switch answer {
        case .loggedIn:
            let link = FakeSSHLink()

            let (holdsItsEnd, playing) = play.withLock { play in
                play.links.append(link)

                return (play.holdsTheEndOfLinks, play.playing)
            }

            if holdsItsEnd {
                link.holdItsEnd()
            }

            if let playing {
                link.play { line, program in
                    playing(server, line, program)
                }
            }

            return link

        case .trouble(let trouble):
            throw trouble
        }
    }
}
