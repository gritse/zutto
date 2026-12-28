//
//  StandingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// Where the app stands with a machine, as tables: the one function of the machine's
/// connection and of what the shared library's part of the state says of its agent,
/// with a row for everything that part can say.
nonisolated struct StandingTests {
    private static func record(_ phase: ConnectionPhase) -> ConnectionRecord {
        var record = ConnectionRecord(number: 1, phase: phase)

        if case .failed(let trouble) = phase {
            record.failedWith = trouble
            record.waitsFor = trouble.waitsForThePerson ? trouble : nil
        }

        return record
    }

    private static func catalog(_ phase: CatalogPhase) -> MachineCatalog {
        var catalog = MachineCatalog()

        catalog.phase = phase

        return catalog
    }

    // MARK: Connected, and being connected to

    struct Connecting: Sendable, CustomTestStringConvertible {
        /// The agent: followed, being connected to, or not asked yet.
        let agent: CatalogPhase?
        let connection: ConnectionPhase?
        let standing: Standing

        var testDescription: String {
            "\(agent.map { "\($0)" } ?? "no agent yet"), \(connection.map { "\($0)" } ?? "no connection")"
        }
    }

    /// Connected is an agent that is followed over a link that is there. A link
    /// whose agent still connects is being connected to, at the stage of the agent;
    /// and a link let go of for want of a rider is never connected.
    @Test(arguments: [
        Connecting(agent: .ready, connection: .open, standing: .connected),
        Connecting(agent: .ready, connection: .doubted, standing: .connected),

        // The link went, and whoever follows the agent has not heard of it yet.
        Connecting(agent: .ready, connection: .resting, standing: .connecting(.reaching)),
        Connecting(agent: .ready, connection: .idle, standing: .connecting(.reaching)),
        Connecting(agent: .ready, connection: .unproven, standing: .troubled(Trouble(.noAnswer, isTriedAgain: true))),
        Connecting(agent: .ready, connection: .failed(.ended(.machineClosed)), standing: .troubled(Trouble(.connectionLost, isTriedAgain: true))),

        Connecting(agent: .connecting, connection: .open, standing: .connecting(.agent)),
        Connecting(agent: .connecting, connection: .doubted, standing: .connecting(.agent)),
        Connecting(agent: .connecting, connection: .trying, standing: .connecting(.reaching)),
        Connecting(agent: .connecting, connection: .idle, standing: .connecting(.reaching)),
        Connecting(agent: .connecting, connection: .resting, standing: .connecting(.reaching)),
        Connecting(agent: .connecting, connection: nil, standing: .connecting(.reaching)),

        // An agent that was let go of, as the app was left, or is not asked: what its connection says.
        Connecting(agent: .connecting, connection: .failed(.noAnswer), standing: .troubled(Trouble(.noAnswer))),
        Connecting(agent: .connecting, connection: .failed(.unknownHostKey(.golden)), standing: .troubled(Trouble(.hostKeyUnknown))),
        Connecting(agent: .connecting, connection: .withoutKey, standing: .troubled(Trouble(.phoneKeyUnusable, at: .reaching))),
        Connecting(agent: .connecting, connection: .heldBack, standing: .troubled(Trouble(.noAnswer, isTriedAgain: true))),

        Connecting(agent: nil, connection: nil, standing: .connecting(.reaching)),
        Connecting(agent: nil, connection: .idle, standing: .connecting(.reaching)),
        Connecting(agent: nil, connection: .trying, standing: .connecting(.reaching)),
        Connecting(agent: nil, connection: .open, standing: .connecting(.agent)),
        Connecting(agent: nil, connection: .withoutKey, standing: .troubled(Trouble(.phoneKeyUnusable, at: .reaching))),
        Connecting(agent: nil, connection: .failed(.loginRefused), standing: .troubled(Trouble(.loginRefused))),
        Connecting(agent: nil, connection: .heldBack, standing: .troubled(Trouble(.noAnswer, isTriedAgain: true))),
    ])
    func connectedIsAnAgentThatIsFollowedOverALink(row: Connecting) {
        let standing = Standing(connection: row.connection.map(Self.record), catalog: row.agent.map(Self.catalog))

        #expect(standing == row.standing)
    }

    /// A machine that is held back and waits for nothing else is asked when its hold
    /// ends, which its trouble says; one that waits for the person is not.
    @Test func aMachineThatIsAskedWhenItsHoldEndsSaysSo() {
        var record = Self.record(.failed(.tooSlow))

        record.loginNotTakenAt = .now

        #expect(Standing(connection: record, catalog: Self.catalog(.connecting)) == .troubled(Trouble(.noAnswer, at: .login, isTriedAgain: true)))

        record = Self.record(.failed(.loginRefused))
        record.loginNotTakenAt = .now

        #expect(Standing(connection: record, catalog: Self.catalog(.connecting)) == .troubled(Trouble(.loginRefused)))
    }

    // MARK: The agent's troubles

    /// What a screen is told of an agent that was not reached: the kind, the stage,
    /// the remedy, the sentence and what the machine said.
    struct Row: Sendable, CustomTestStringConvertible {
        let trouble: CatalogTrouble
        var connection = ConnectionPhase.open
        var notRun: SSHTrouble?
        let kind: Trouble.Kind
        var stage = ConnectionStage.agent
        let remedy: Remedy
        var said: String?
        let sentence: String

        /// Whether the row is of a machine that is tried again by itself, or of one
        /// that is not; `nil` for both.
        var isTriedAgain: Bool?

        var testDescription: String {
            "\(trouble) over \(connection)"
        }
    }

    private static let lost = "The connection to the machine was lost."
    private static let failed = "Zutto on the machine could not be reached. It may be of another version than this app."

    static let rows = [
        // A Mac, and a Linux machine.
        Row(trouble: .notInstalled, kind: .agentMissing, remedy: .updateThere,
            sentence: "Zutto was not found on the machine. On a Mac, install Zutto and open it once. On Linux, install zutto-session."),
        Row(trouble: .programNotFound, kind: .agentMissing, remedy: .updateThere,
            sentence: "Zutto was not found on the machine. On a Mac, install Zutto and open it once. On Linux, install zutto-session."),
        Row(trouble: .agentNotRunning, kind: .agentNotRunning, remedy: .tryAgain,
            sentence: "Zutto is not running on the machine. On a Mac it runs while somebody is logged in there."),
        Row(trouble: .notListening("no such file"), kind: .agentNotRunning, remedy: .tryAgain,
            sentence: "Zutto is not running on the machine. On a Mac it runs while somebody is logged in there."),
        Row(trouble: .noAnswer, kind: .agentSilent, remedy: .tryAgain, sentence: "Zutto on the machine does not answer."),
        Row(trouble: .noReply, kind: .agentSilent, remedy: .tryAgain, sentence: "Zutto on the machine does not answer."),
        Row(trouble: .olderVersion, kind: .agentTooOld, remedy: .updateThere, sentence: "Zutto on the machine is older than this app needs. Update it there."),
        Row(trouble: .tooOld, kind: .agentTooOld, remedy: .updateThere, sentence: "Zutto on the machine is older than this app needs. Update it there."),
        Row(trouble: .otherVersion, kind: .thisAppTooOld, remedy: .updateThisApp, sentence: "Zutto on the machine is newer than this app. Update this app."),
        Row(trouble: .unreadable, kind: .agentFailed, remedy: .tryAgain, sentence: failed),
        Row(trouble: .handingOver, kind: .agentFailed, remedy: .tryAgain, sentence: failed),
        Row(trouble: .refused(status: 64, message: "no version in common"), kind: .agentFailed, remedy: .tryAgain, said: "no version in common", sentence: failed),
        Row(trouble: .refused(status: 64, message: ""), kind: .agentFailed, remedy: .tryAgain, sentence: failed),

        // What an agent refuses with is another machine's text: its last line, cleaned and cut, as what the program said.
        Row(trouble: .refused(status: 65, message: "a first line\n  the \u{1B}[31mlast\u{7} one\u{0}  \n\n"), kind: .agentFailed, remedy: .tryAgain,
            said: "the [31mlast one", sentence: failed),
        Row(trouble: .refused(status: 65, message: String(repeating: "x", count: 5000)), kind: .agentFailed, remedy: .tryAgain,
            said: RemoteStatus.reason(in: String(repeating: "x", count: 5000)), sentence: failed),
        Row(trouble: .linkFailed(status: 3, said: "it broke"), kind: .agentFailed, remedy: .tryAgain, said: "it broke", sentence: failed),
        Row(trouble: .agentNotStarted(said: "the catalog cannot be read"), kind: .agentFailed, remedy: .tryAgain, said: "the catalog cannot be read", sentence: failed),

        // The agent's connection ended without a word, the link being there; and with the link.
        Row(trouble: .connectionEnded, kind: .connectionLost, remedy: .tryAgain, sentence: lost),
        Row(trouble: .connectionEnded, connection: .failed(.ended(.machineClosed)), kind: .connectionLost, stage: .reaching, remedy: .tryAgain, sentence: lost),
        Row(trouble: .connectionEnded, connection: .unproven, kind: .noAnswer, stage: .reaching, remedy: .tryAgain, sentence: "The machine does not answer."),
        Row(trouble: .noReply, connection: .unproven, kind: .noAnswer, stage: .reaching, remedy: .tryAgain, sentence: "The machine does not answer."),

        // Whatever the agent said, it said over a link that worked: what happened to the link since stands
        // while the machine is tried again, as the next try meets it.
        Row(trouble: .notInstalled, connection: .unproven, kind: .noAnswer, stage: .reaching, remedy: .tryAgain, sentence: "The machine does not answer.",
            isTriedAgain: true),
        Row(trouble: .agentNotRunning, connection: .failed(.ended(.machineClosed)), kind: .connectionLost, stage: .reaching, remedy: .tryAgain, sentence: lost,
            isTriedAgain: true),
        Row(trouble: .otherVersion, connection: .failed(.offline), kind: .offline, stage: .reaching, remedy: .tryAgain, sentence: "This iPhone is offline.",
            isTriedAgain: true),

        // A trouble of the agent's that lasts stands whatever happened to the link since: nothing tries again,
        // and "does not answer" would say nothing of what the person can do.
        Row(trouble: .notInstalled, connection: .unproven, kind: .agentMissing, remedy: .updateThere,
            sentence: "Zutto was not found on the machine. On a Mac, install Zutto and open it once. On Linux, install zutto-session.", isTriedAgain: false),
        Row(trouble: .agentNotRunning, connection: .failed(.ended(.machineClosed)), kind: .agentNotRunning, remedy: .tryAgain,
            sentence: "Zutto is not running on the machine. On a Mac it runs while somebody is logged in there.", isTriedAgain: false),
        Row(trouble: .otherVersion, connection: .failed(.offline), kind: .thisAppTooOld, remedy: .updateThisApp,
            sentence: "Zutto on the machine is newer than this app. Update this app.", isTriedAgain: false),
        Row(trouble: .tooOld, connection: .heldBack, kind: .agentTooOld, remedy: .updateThere,
            sentence: "Zutto on the machine is older than this app needs. Update it there.", isTriedAgain: false),
        Row(trouble: .notInstalled, connection: .resting, kind: .agentMissing, remedy: .updateThere,
            sentence: "Zutto was not found on the machine. On a Mac, install Zutto and open it once. On Linux, install zutto-session."),

        // The way to the machine failed: what it was is the connection's to say.
        Row(trouble: .notReached("noAnswer"), connection: .failed(.noAnswer), kind: .noAnswer, stage: .reaching, remedy: .tryAgain,
            sentence: "The machine does not answer."),
        Row(trouble: .notReached("noAnswer"), connection: .failed(.tooSlow), kind: .noAnswer, stage: .login, remedy: .tryAgain,
            sentence: "The machine answered and did not finish the login in time."),
        Row(trouble: .notReached("offline"), connection: .failed(.offline), kind: .offline, stage: .reaching, remedy: .tryAgain,
            sentence: "This iPhone is offline."),
        Row(trouble: .needsThePerson("loginRefused"), connection: .failed(.loginRefused), kind: .loginRefused, stage: .login, remedy: .showPhoneKey,
            sentence: "The machine does not take this iPhone's key for this user. Add the key's line to authorized_keys there."),
        Row(trouble: .needsThePerson("hostKeyUnknown"), connection: .failed(.unknownHostKey(.golden)), kind: .hostKeyUnknown, stage: .hostKey, remedy: .compareHostKey,
            sentence: "The machine shows a host key that nobody trusted yet. Compare it with the machine's own before you trust it."),
        Row(trouble: .needsThePerson("phoneKeyUnusable"), connection: .withoutKey, kind: .phoneKeyUnusable, stage: .reaching, remedy: .showPhoneKey,
            sentence: "This iPhone's key cannot be used."),

        // Where the connection says nothing, the word names the kind.
        Row(trouble: .notReached("unknownName"), connection: .idle, kind: .unknownName, stage: .reaching, remedy: .tryAgain,
            sentence: "No machine is known by this name."),
        Row(trouble: .notReached("the connection to the machine ended"), connection: .idle, kind: .connectionLost, stage: .reaching, remedy: .tryAgain, sentence: lost),
        Row(trouble: .notReached("a signal ended the program on the machine"), kind: .connectionLost, remedy: .tryAgain, sentence: lost),

        // A program the machine did not run on a link that works.
        Row(trouble: .notReached("the machine's ssh server refused one more session on the shared connection (MaxSessions)"), notRun: .channelRefused,
            kind: .tooManySessions, remedy: .tryAgain, sentence: "The machine's SSH server takes no more sessions on one connection."),
        Row(trouble: .notReached("commandRefused"), notRun: .commandRefused, kind: .agentFailed, remedy: .tryAgain, sentence: failed),
        Row(trouble: .notReached("programNotStarted"), notRun: .programNotStarted, kind: .agentSilent, remedy: .tryAgain,
            sentence: "Zutto on the machine does not answer."),
    ]

    /// Each row, tried again by itself and not: a trouble stays what it is through
    /// the tries the engine makes, and says which of the two it is.
    @Test(arguments: rows, [true, false])
    func anAgentThatIsNotReachedIsATroubleWithItsStageRemedySentenceAndWords(row: Row, isTriedAgain: Bool) {
        guard row.isTriedAgain == nil || row.isTriedAgain == isTriedAgain else {
            return
        }

        var record = Self.record(row.connection)

        record.notRun = row.notRun

        let phase = isTriedAgain ? CatalogPhase.reconnecting(row.trouble) : .unreachable(row.trouble)
        let standing = Standing(connection: record, catalog: Self.catalog(phase))

        // An agent that hands over is no trouble while it is followed: below.
        guard !(isTriedAgain && row.trouble == .handingOver) else {
            #expect(standing == .updating)

            return
        }

        guard case .troubled(let trouble) = standing else {
            Issue.record("\(standing) is no trouble")

            return
        }

        #expect(trouble.kind == row.kind)
        #expect(trouble.stage == row.stage)
        #expect(trouble.remedy == row.remedy)
        #expect(trouble.said == row.said)
        #expect(trouble.isTriedAgain == isTriedAgain)
        #expect(String(localized: trouble.explanation) == row.sentence)
        #expect(trouble == Trouble(row.kind, at: row.stage, said: row.said, isTriedAgain: isTriedAgain))
    }

    /// Every kind of trouble there is has a row, here or among the logins', and
    /// every trouble the shared library can say has one here.
    @Test func everyKindOfTroubleThereIsHasARow() {
        #expect(Set(Self.rows.map(\.kind) + LoginEndTests.rows.map(\.kind)) == Set(Trouble.Kind.allCases))

        let said = Set(Self.rows.map { Self.word(of: $0.trouble) })

        #expect(said == [
            "notListening", "noAnswer", "unreadable", "refused", "connectionEnded", "noReply", "notReached", "needsThePerson", "notInstalled",
            "agentNotRunning", "otherVersion", "olderVersion", "handingOver", "linkFailed", "programNotFound", "tooOld", "agentNotStarted",
        ])
    }

    /// The trouble's case, without what it carries: the compiler asks for a new one.
    private static func word(of trouble: CatalogTrouble) -> String {
        switch trouble {
        case .notListening: "notListening"
        case .noAnswer: "noAnswer"
        case .unreadable: "unreadable"
        case .refused: "refused"
        case .connectionEnded: "connectionEnded"
        case .noReply: "noReply"
        case .notReached: "notReached"
        case .needsThePerson: "needsThePerson"
        case .notInstalled: "notInstalled"
        case .agentNotRunning: "agentNotRunning"
        case .otherVersion: "otherVersion"
        case .olderVersion: "olderVersion"
        case .handingOver: "handingOver"
        case .linkFailed: "linkFailed"
        case .programNotFound: "programNotFound"
        case .tooOld: "tooOld"
        case .agentNotStarted: "agentNotStarted"
        }
    }

    /// An agent that hands over to a newer one is updating while it is followed,
    /// whatever its connection says; one that kept handing over is a trouble that
    /// lasts, whatever happened to the link since.
    @Test(arguments: [ConnectionPhase.open, .idle, .failed(.ended(.machineClosed))])
    func anAgentThatHandsOverIsUpdating(connection: ConnectionPhase) {
        let givenUp = Standing(connection: Self.record(connection), catalog: Self.catalog(.unreachable(.handingOver)))

        #expect(Standing(connection: Self.record(connection), catalog: Self.catalog(.reconnecting(.handingOver))) == .updating)
        #expect(givenUp == .troubled(Trouble(.agentFailed)))
    }

    /// What was wrong stays what is shown through the next try, as the agent's
    /// follower tries again: the connection keeps what its last try came to.
    @Test func aTroubleStaysWhatItIsThroughTheNextTry() {
        var record = Self.record(.failed(.tooSlow))
        let phase = CatalogPhase.reconnecting(.notReached("noAnswer"))
        let standing = Standing.troubled(Trouble(.noAnswer, at: .login, isTriedAgain: true))

        #expect(Standing(connection: record, catalog: Self.catalog(phase)) == standing)

        record.phase = .trying

        #expect(Standing(connection: record, catalog: Self.catalog(phase)) == standing)

        record.phase = .failed(.tooSlow)

        #expect(Standing(connection: record, catalog: Self.catalog(phase)) == standing)
    }

    /// A screen makes a trouble of an agent's kind with the stage and the remedy the
    /// engine gives it, and may say what the machine said.
    @Test func aTroubleMadeByAScreenHasItsKindsUsualStageAndRemedy() {
        for row in Self.rows where row.stage == Trouble(row.kind).stage {
            #expect(Trouble(row.kind).remedy == row.remedy, "\(row.kind)")
            #expect(!Trouble(row.kind).isTriedAgain)
            #expect(Trouble(row.kind).said == nil)
        }

        #expect(Trouble(.agentFailed, said: "words").said == "words")
        #expect(Trouble(.agentFailed, said: "").said == nil)
        #expect(Trouble(.agentSilent, isTriedAgain: true) != Trouble(.agentSilent))
    }
}
