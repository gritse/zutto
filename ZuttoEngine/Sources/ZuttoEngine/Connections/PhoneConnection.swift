//
//  PhoneConnection.swift
//  ZuttoEngine
//

internal import os
internal import ZuttoClient
internal import ZuttoSSH

/// The one connection to a machine as its record says it: at most one link, one SSH
/// connection that is logged in, which belongs to this alone and is shared by whoever
/// asks for it, each through a small `MachineConnection` of its own (`PhoneAsker`).
///
/// ```
/// no link ──► one try under way ──► a link ──► no link
///              └─ everyone who asks      ├─ doubted: proven at once, ended if it does not answer
///                 meanwhile waits        └─ ended: see below
/// ```
///
/// A link ends when the app is left, after a proof that failed, when the network or
/// the machine ends it, when the machine went or is reached elsewhere or as somebody
/// else now (`end()`), and when no program has ridden it for half a minute. Nothing
/// else ends one, and nothing here makes one again by itself: the next who asks does.
///
/// A link is closed in order, so that what was sent on it still arrives, or given up
/// (`SSHLink.abort`), so that nothing more of it leaves the phone. It is given up
/// when it did not prove itself, when it ends while it is in doubt, and when the
/// app's leaving could not close it behind the machine's word in its time: whoever
/// typed into it is told that this is in doubt, and it must not arrive later and
/// answer another question. A link is in doubt while it is being proven, which a
/// program that was closed here without the machine's word that it is over has
/// done too (`LinkRiders`).
///
/// A trouble only the person can mend is kept: while it is, whoever asks is told so
/// at once, and no network is touched for the machine, until the person's go-ahead.
/// Servers ban an address that keeps offering a key they refuse. So the connection
/// is also told until when its machine is held back (`holdBack`), which the state
/// decides: until then whoever asks through `whenOpen` is told so at once and gets no
/// try. The person's own try passes it, as the state lifts the hold until that try
/// begins; and the one try the engine begins itself (`askAgain`) the state has
/// decided with the same moment before.
///
/// A try that is under way when the app is left goes on for the time the leaving has
/// (`PhoneConnection+Leaving.swift`).
///
/// What it does, it reports, each report under the connection's number.
final class PhoneConnection {
    /// What a `whenOpen` came to: the link that is there, by its number, or why none
    /// is.
    struct Answer {
        var link: Int?
        var failure: SessionLaunchError?
    }

    /// What this phone can log in with now.
    enum Key {
        case ready(SSHSigner)

        /// It is not known yet whether there is a key.
        case awaited

        /// There is none that can be used.
        case unusable
    }

    /// What every connection reaches the outside through.
    struct Services {
        var ssh: any SSHConnecting
        var limits: SSHLimits
        var times: ConnectionTimes
        var timing: any RetryTiming

        /// This phone's key as it is now.
        var key: () -> Key

        /// The host key that is kept for a place now, as its line. It is asked when a
        /// link is made, so that a key trusted a moment ago counts.
        var hostKey: (HostPlace) -> String?
    }

    /// The link there is, and what goes on with it.
    struct Holding {
        /// Tells this link from the ones before and after it on this connection.
        let number: Int

        let link: any SSHLink

        /// Ends when the link did. It is handed over with a link the app lets go of,
        /// whose end is waited for before the app says that it is done.
        let ended: AsyncStream<Void>

        /// The programs that ride it.
        let riders = LinkRiders()

        /// How many programs are being started on it.
        var starting = 0

        /// What reads the link's events.
        var listening: Task<Void, Never>?

        /// The wait after which a link nobody rides is let go.
        var resting: Task<Void, Never>?

        /// The proof under way, if the link is in doubt.
        var proving: Task<Void, Never>?

        /// Whether it did not prove itself and was given up for that, and what waits
        /// for it to say how it ended: its own end is what is told of it
        /// (`gaveUpUnproven`).
        var isUnproven = false
        var awaitingItsEnd: CheckedContinuation<Void, Never>?

        /// Who waits to hear what the proof comes to (`whenProven`).
        var awaitingTheProof: [CheckedContinuation<Bool, Never>] = []
    }

    /// What a try came to.
    enum Attempt {
        /// It made a link, the one with this number.
        case link(Int)

        /// It failed, and why.
        case failed(SSHTrouble)

        /// It came to nothing that is handed out: it was given up before it was
        /// answered, or it made a link after the app was left, which was closed again.
        /// Whoever waited for it looks again at what there is now.
        case givenUp
    }

    let request: ConnectionRequest
    let services: Services

    /// Tells what the connection did.
    private let onReport: (ConnectionReport) -> Void

    /// Whether the app is in front. Otherwise nothing is made.
    var isThere: Bool

    /// Whether the connection is over: its machine went or is reached otherwise now.
    var isOver = false

    /// The trouble that is kept because only the person can mend it. Whoever asks is
    /// told it at once.
    var kept: SSHTrouble?

    /// Until when the machine is held back, as the state says it, and the wait for
    /// that moment while the app is in front.
    var heldBackUntil: ContinuousClock.Instant?

    /// The moment of a hold that was said to be over: each is said once.
    var saidOver: ContinuousClock.Instant?
    var pause: Task<Void, Never>?

    /// The try under way, which everyone who asks meanwhile waits for.
    var trying: (number: Int, task: Task<Attempt, Never>)?

    var tries = 0

    var holding: Holding?

    /// Why the program asked last was not run, if it was not: said once, and taken
    /// back once a program runs.
    var notRun: SSHTrouble?

    /// How many links were numbered.
    var links = 0

    init(_ request: ConnectionRequest, isThere: Bool, services: Services, onReport: @escaping (ConnectionReport) -> Void) {
        self.request = request
        self.isThere = isThere
        self.services = services
        self.onReport = onReport
    }

    /// Waits until the link is there, making it when it is not. Everyone who asks
    /// while a try is under way waits for that one try, and whoever asks while the
    /// link is being proven waits for the proof.
    func whenOpen() async -> Answer {
        while true {
            switch next() {
            case .answered(let answer):
                return answer

            // Proven, the link is there; not proven, it ended, and another is made.
            case .proof(let proof):
                await proof.value

            // What the try came to is the answer only when it still is what there is:
            // a link that was taken out again, a try that was given up, and a trouble
            // only the person can mend that is not kept any more, as the person saw to
            // it in the same moment, are behind. Whoever waited then looks again, and
            // waits for the next try.
            case .attempt(let attempt):
                switch await attempt.value {
                case .link(let link) where holding?.number != link:
                    continue

                case .link(let link):
                    return Answer(link: link)

                case .failed(let trouble) where trouble.waitsForThePerson && kept != trouble:
                    continue

                case .failed(let trouble):
                    return Answer(failure: SessionLaunchError(trouble))

                case .givenUp:
                    continue
                }
            }
        }
    }

    /// The person's go-ahead: the trouble that was kept is let go of.
    func goAhead() {
        kept = nil
    }

    /// Asks the machine once although a trouble is kept, as a return to the app does
    /// for a login the machine refused. The trouble stays kept until the machine
    /// answers: taken, it is let go of, and a try that is given up changes nothing.
    func askAgain() {
        guard !isOver, isThere, holding == nil, trying == nil, case .ready(let signer) = services.key() else {
            return
        }

        _ = attempt(with: signer)
    }

    /// The app is in front. A hold whose moment is past by now is said to be over:
    /// the state looked at this return an instant earlier, when the moment may still
    /// have been to come, and nothing else would have the machine asked again.
    func there() {
        isThere = true

        if !isOver, let moment = heldBackUntil, saidOver != moment, services.timing.now >= moment {
            saidOver = moment
            report(.pauseOver)
        }

        awaitThePause()
    }

    /// The machine went, or is reached elsewhere or as somebody else now: the
    /// connection is over. A try under way is given up, the link is closed at once,
    /// and whoever still asks is told that it is over. A link that is in doubt then,
    /// as it is being proven, is given up: what was sent on it may not have
    /// arrived, and is not to arrive later.
    func end() {
        isOver = true
        kept = nil
        notRun = nil
        awaitThePause()
        giveUpTheTry()

        let isInDoubt = holding?.proving != nil || holding?.riders.isInDoubt == true
        let link = takeOut()?.link

        if isInDoubt {
            link?.abort()
        } else {
            link?.close()
        }
    }

    func report(_ report: ConnectionReport) {
        EngineLog.connections.notice("Connection \(self.request.connection, privacy: .public) of \(self.request.machine.rawValue, privacy: .public): \(report.word, privacy: .public)")
        onReport(report)
    }

    /// What a `whenOpen` waits for next, or its answer.
    private enum Next {
        case answered(Answer)
        case proof(Task<Void, Never>)
        case attempt(Task<Attempt, Never>)
    }

    /// Decides what whoever asks for the link waits for, beginning a try when one is
    /// needed. Nothing is made while the app is away, once the connection is over, or
    /// while a trouble is kept; a try that is under way all the same, as a return to
    /// the app began it, is waited for. Nor is a try made while the machine is held
    /// back.
    private func next() -> Next {
        if isOver {
            return .answered(Answer(failure: .connectionOver))
        }

        guard isThere else {
            return .answered(Answer(failure: .away))
        }

        if let holding {
            if let proving = holding.proving {
                return .proof(proving)
            }

            // Whoever was told that the link is there is about to ride it.
            rest()

            return .answered(Answer(link: holding.number))
        }

        if let trying {
            return .attempt(trying.task)
        }

        if let kept {
            return .answered(Answer(failure: SessionLaunchError(kept)))
        }

        if isHeldBack {
            return .answered(Answer(failure: .heldBack))
        }

        switch services.key() {
        case .ready(let signer):
            return .attempt(attempt(with: signer))

        case .awaited:
            report(.noKey)

            return .answered(Answer(failure: .phoneKeyAwaited))

        case .unusable:
            report(.noKey)

            return .answered(Answer(failure: .phoneKeyUnusable))
        }
    }

    /// Takes the link out: it is this connection's no more, nothing of it is
    /// reported any more, and whoever is handed it closes it.
    ///
    /// - Parameter isHeardOn: Whether its events are read on, for whoever waits for
    ///   its end (`Holding.ended`).
    /// - Returns: The link with the programs that ride it, or `nil` without one.
    func takeOut(isHeardOn: Bool = false) -> Holding? {
        guard let holding else {
            return nil
        }

        self.holding = nil
        notRun = nil
        holding.resting?.cancel()
        holding.proving?.cancel()

        if !isHeardOn {
            holding.listening?.cancel()
        }

        // A proof that failed waits for nothing more: whoever took the link out
        // says what became of it. And whoever waited for the proof is told at once:
        // nothing proves the link here now.
        var taken = holding

        taken.awaitingItsEnd = nil
        taken.awaitingTheProof = []
        holding.awaitingItsEnd?.resume()

        for waiting in holding.awaitingTheProof {
            waiting.resume(returning: false)
        }

        return taken
    }
}

nonisolated extension ConnectionReport {
    /// The report as one word for the log, without what a trouble carries.
    var word: String {
        switch self {
        case .trying: "trying"
        case .opened: "opened"
        case .noKey: "no key"
        case .pauseOver: "held back no more"
        case .doubted: "doubted"
        case .proven: "proven"
        case .unproven: "unproven"
        case .rested: "rested"
        case .failed(let trouble): "failed, " + (Trouble(of: trouble)?.kind.rawValue ?? "given up")
        case .cut: "cut by the app's leaving"
        case .unused: "made after the app was left, and closed"
        case .ended: "ended"
        case .notRun(let trouble): "a program was not run, " + (Trouble(of: trouble)?.kind.rawValue ?? "given up")
        case .ran: "a program runs again"
        }
    }
}
