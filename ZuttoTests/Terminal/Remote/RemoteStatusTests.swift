//
//  RemoteStatusTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

/// What it means for a tab how a command ended on another machine: the table the app
/// goes by. Only one row says that a session is gone.
struct RemoteStatusTests {
    private static let sshSaid = "ssh: connect to host 192.0.2.1 port 22: Operation timed out"
    private static let notReached = SessionLaunchError.hostNotReached(reason: sshSaid)

    /// When nothing came back from the machine, nothing is known of what the
    /// command did there.
    @Test func onlyAnEndOfSSHItselfLeavesOpenWhatTheCommandDid() {
        let ofSSH: [RemoteEnding] = [.exited(255), .cutShort, .unknown]
        let ofTheCommand: [RemoteEnding] = [.exited(0), .exited(64), .exited(69), .exited(73), .exited(75), .exited(127)]

        #expect(ofSSH.filter(RemoteStatus.isOfSSHItself) == ofSSH)
        #expect(ofTheCommand.filter(RemoteStatus.isOfSSHItself) == [])
    }

    // MARK: The connection, before the session's hello

    /// The one status that says a session is gone: the machine answered, the program
    /// ran, and no session listens. A new session may take its place.
    @Test func machineThatAnsweredWithNoSuchSessionSaysThatItIsGone() {
        let loss = RemoteStatus.loss(ofConnect: .exited(69), greeted: false, said: "", on: .linux)

        #expect(loss == .unreachable)
        #expect(loss.saysTheSessionIsGone)
    }

    /// `connect` ends with success when its own input ends, and so does whatever a
    /// machine runs in its place. Before the session spoke that proves nothing about
    /// the session: it is not replaced, and one that is really gone answers 69 the
    /// next time.
    @Test func connectThatEndedWellBeforeTheSessionSpokeDoesNotSayThatItIsGone() {
        let loss = RemoteStatus.loss(ofConnect: .exited(0), greeted: false, said: "", on: .linux)

        #expect(loss == .connectionLost)
        #expect(!loss.saysTheSessionIsGone)
        #expect(loss.canBeTriedAgain)
    }

    @Test(arguments: [
        (RemoteEnding.exited(64), SessionLoss.couldNotReach(.agentTooOld(.linux))),
        (.exited(71), .couldNotReach(.remoteFailed(command: "connect", status: 71))),
        (.exited(75), .noAnswer),
        (.exited(77), .couldNotReach(.remoteFailed(command: "connect", status: 77))),
        (.exited(1), .couldNotReach(.remoteFailed(command: "connect", status: 1))),
        (.exited(126), .couldNotReach(.agentMissing(.linux))),
        (.exited(127), .couldNotReach(.agentMissing(.linux))),
        (.exited(255), .couldNotReach(notReached)),
        (.cutShort, .couldNotReach(notReached)),
        (.unknown, .connectionLost),
    ])
    func everyOtherEndBeforeTheSessionSpokeLeavesASessionThatMayRun(ending: RemoteEnding, loss: SessionLoss) {
        let told = RemoteStatus.loss(ofConnect: ending, greeted: false, said: Self.sshSaid, on: .linux)

        #expect(told == loss)
        #expect(!told.saysTheSessionIsGone)
        #expect(told.leavesASessionNobodyCanSpeakTo)
    }

    /// A program built for another kind of processor, which the machine's shell read
    /// as a script, is one that cannot be run there; a 2 that says nothing of it is
    /// the program's.
    @Test(arguments: [
        "/home/claude/.local/bin/zutto-session: 1: Syntax error: word unexpected (expecting \")\")",
        "/home/claude/.local/bin/zutto-session: line 1: syntax error: unexpected \"(\"",
        "env: can't execute 'zutto-session': Exec format error",
    ])
    func programOfAnotherProcessorCannotBeRun(said: String) {
        #expect(RemoteStatus.loss(ofConnect: .exited(2), greeted: false, said: said, on: .linux) == .couldNotReach(.agentMissing(.linux)))
        #expect(RemoteStatus.loss(ofConnect: .exited(2), greeted: false, said: "", on: .linux) == .couldNotReach(.remoteFailed(command: "connect", status: 2)))
    }

    // MARK: The connection, after the session's hello

    @Test func connectThatEndedWellAfterTheSessionSpokeHadASessionThatEnded() {
        #expect(RemoteStatus.loss(ofConnect: .exited(0), greeted: true, said: "", on: .linux) == .sessionEnded)
    }

    /// Whatever else ended it, the session runs on, and no new one is started.
    @Test(arguments: [RemoteEnding.exited(255), .exited(69), .exited(1), .exited(127), .cutShort, .unknown])
    func anyOtherEndAfterTheSessionSpokeIsAConnectionThatWasLost(ending: RemoteEnding) {
        let loss = RemoteStatus.loss(ofConnect: ending, greeted: true, said: Self.sshSaid, on: .linux)

        #expect(loss == .connectionLost)
        #expect(!loss.saysTheSessionIsGone)
    }

    // MARK: What ssh said

    @Test(arguments: [
        ("", ""),
        ("\n\n", ""),
        ("Host key verification failed.\r\n", "Host key verification failed."),
        ("Warning: Permanently added 'x' (ED25519) to the list of known hosts.\r\nclaude@x: Permission denied (publickey,password).\r\n\n", "claude@x: Permission denied (publickey,password)."),
        ("ssh: \u{1B}[31mno\u{07} route\u{1B}[0m\n", "ssh: [31mno route[0m"),
        ("   kex_exchange_identification: Connection closed by remote host  \n", "kex_exchange_identification: Connection closed by remote host"),
    ])
    func reasonIsTheLastLineSSHSaidWithoutWhatWouldMoveTheCursor(said: String, reason: String) {
        #expect(RemoteStatus.reason(in: said) == reason)
    }

    @Test func longLineIsCut() {
        let reason = RemoteStatus.reason(in: String(repeating: "x", count: 500))

        #expect(reason == String(repeating: "x", count: 200) + "…")
    }

    /// The machine's `sshd` refusing one more session on the shared connection
    /// (`MaxSessions`): told as such, and the connection is not in doubt.
    @Test func aSessionRefusedByTheMachinesSSHServerIsToldAndPutsNothingInDoubt() {
        let said = "mux_client_request_session: session request failed: Session open refused by peer\r\n"

        #expect(RemoteStatus.loss(ofConnect: .exited(255), greeted: false, said: said, on: .linux) == .couldNotReach(.sessionsRefused))
        #expect(!RemoteStatus.putsConnectionInDoubt(.exited(255), said: said))
        #expect(RemoteStatus.putsConnectionInDoubt(.exited(255), said: "ssh: connect to host x port 22: Connection refused"))
    }

    /// No route to a machine adds the hint about Local Network, for Linux machines too.
    @Test func noRouteToAMachineSaysWhereLocalNetworkIsAllowed() {
        let loss = SessionLoss.couldNotReach(.hostNotReached(reason: "ssh: connect to host 10.0.0.2 port 22: No route to host"))

        #expect(loss.message(onThisMac: false).contains("Local Network"))
        #expect(!SessionLoss.couldNotReach(.hostNotReached(reason: "Connection refused")).message(onThisMac: false).contains("Local Network"))
    }

    /// A tab runs its machine's agent: no program there is the agent's to install, by kind.
    @Test func aMissingAgentIsWordedForTheMachinesKind() {
        #expect(RemoteStatus.loss(ofConnect: .exited(127), greeted: false, said: "", on: .mac) == .couldNotReach(.agentMissing(.mac)))
        #expect(RemoteStatus.loss(ofConnect: .exited(64), greeted: false, said: "", on: .mac) == .couldNotReach(.agentTooOld(.mac)))
    }
}
