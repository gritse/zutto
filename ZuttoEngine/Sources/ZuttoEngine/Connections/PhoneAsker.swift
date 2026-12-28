//
//  PhoneAsker.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// The way to one machine as the shared library asks for it (`MachineConnection`),
/// for one who asks: the channel to the machine's agent, or a tab's client. Each has
/// one of its own on the machine's one connection, and it remembers the link its last
/// `whenOpen` answered for: what it runs rides that link, and what it doubts is that
/// link.
///
/// How it keeps what `MachineConnection` asks of whoever fills it:
///
/// | Asked | Kept so |
/// |---|---|
/// | Everyone who asks `whenOpen` waits for one try | One try at a time on the connection; all await what it comes to |
/// | `doubt()` ends nothing | It has the link proven. Only a proof that failed ends one |
/// | A doubted connection is proven before it is used again | The doubt starts the proof itself, at once, one at a time, and a `whenOpen` meanwhile waits for it. A doubt about a link that is not the one there now is dropped |
/// | `run` has a limit of its own | `ConnectionTimes.run`; a machine silent for that long puts the link in doubt |
/// | A machine that refuses one more program is `sessionsRefused` | `ZuttoSSH`'s `channelRefused`, and nothing else |
/// | No program because the connection is gone | The link is dropped, and the next `whenOpen` makes another |
/// | `ending` in the words of `ssh` as a program | `RemoteEnding.of`: a status is the machine's, an end without one is `cutShort`, an end after a close here is `unknown`, and no 255 is made |
///
/// While the app is away, `whenOpen` says so at once and makes nothing. While the
/// connection keeps a trouble only the person can mend, it says that at once, as
/// `needsThePerson`, and touches no network. So it does while the machine is held
/// back, as it did not take a login a moment ago or the app's leaving cut its tries
/// too often: as one not reached, until the moment the state decided. Whoever asks
/// again and again gets no login out of the machine before. Each of these is no
/// trouble of the machine's, and the asker remembers that its last answer was one
/// (`stoodBy`), which the channel to the machine's agent tells apart from a machine
/// not reached. Nobody is told that the connection is there when its link was taken
/// out again in the same moment.
///
/// When the app is left, what a program was sent before has arrived when the program
/// was closed here by then: the link is closed only behind the machine's word that
/// the program ended, or when that does not come in time. Of a program that is still
/// open then, what it was sent has left the phone, and no more is known: a machine
/// ends a program with its link, whatever that had not read yet.
final class PhoneAsker: MachineConnection {
    private let connection: PhoneConnection

    /// The link the last `whenOpen` answered for.
    private var link: Int?

    /// Why the last thing that was asked was answered at once with no connection,
    /// when it was for no trouble of the machine's; `nil` after every other answer.
    private(set) var stoodBy: StandBy?

    init(_ connection: PhoneConnection) {
        self.connection = connection
    }

    func whenOpen() async -> SessionLaunchError? {
        let answer = await connection.whenOpen()

        if let link = answer.link {
            self.link = link
        }

        stoodBy = answer.failure.flatMap(StandBy.init)

        return answer.failure
    }

    func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram {
        try await run(line: command.line)
    }

    /// Runs one line as the machine's shell reads it.
    func run(line: String) async throws(SessionLaunchError) -> any MachineProgram {
        do throws(SessionLaunchError) {
            let program = try await connection.run(line, onLink: link)

            stoodBy = nil

            return program
        } catch {
            stoodBy = StandBy(error)

            throw error
        }
    }

    /// The doubt is about the link the last `whenOpen` answered for, which is not
    /// always the one its cause rode: the channel to a machine's agent keeps one way
    /// through all its connections, so its late doubt about a connection that ended,
    /// coming after it connected anew, has the new link proven. That costs a proof
    /// of a link that answers, and is left so.
    func doubt() {
        connection.doubt(link: link)
    }

    /// When anything arrived last on the link this one rides, or `nil` once that is gone.
    var heard: ContinuousClock.Instant? {
        connection.heard(onLink: link)
    }

    /// Whether the machine answers on the link this one rides, behind everything that was
    /// sent on it: for one who sends much, and hands on no more than the machine keeps up
    /// with. Unlike a doubt it ends nothing. It is given up after a silence, or at the limit
    /// (`SSHLink.answers`).
    func answers(silence: Duration, within limit: Duration) async -> Bool {
        await connection.answers(onLink: link, silence: silence, within: limit)
    }

    /// Whether the link this one rode stands proven, once the proof under way is
    /// over (`PhoneConnection.whenProven`): for one who doubted it and has
    /// something to ask of a link that answered.
    func whenProven() async -> Bool {
        await connection.whenProven(link: link)
    }

    /// How many wait to hear what the proof of the machine's link comes to, whoever
    /// they are, which the tests ask.
    var awaitingTheProof: Int {
        connection.awaitingTheProof
    }
}
