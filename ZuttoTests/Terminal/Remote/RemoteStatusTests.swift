//
//  RemoteStatusTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What it means for a tab how a command ended on another machine: the table the app
/// goes by. Only one row says that a session is gone.
struct RemoteStatusTests {
    private static let sshSaid = "ssh: connect to host 192.0.2.1 port 22: Operation timed out"
    private static let notReached = SessionLaunchError.hostNotReached(reason: sshSaid)

    // MARK: start

    @Test(arguments: [RemoteEnding.exited(0), .exited(73)])
    func startThatLeavesASessionListeningIsNoFailure(ending: RemoteEnding) {
        #expect(RemoteStatus.failure(ofStart: ending, said: "") == nil)
    }

    @Test(arguments: [
        (RemoteEnding.exited(64), SessionLaunchError.toolTooOld),
        (.exited(69), .startFailed(status: 69, message: "zutto-session: the socket's folder can be used by others")),
        (.exited(70), .startFailed(status: 70, message: "zutto-session: the socket's folder can be used by others")),
        (.exited(71), .startFailed(status: 71, message: "zutto-session: the socket's folder can be used by others")),
        (.exited(75), .startFailed(status: 75, message: "zutto-session: the socket's folder can be used by others")),
        (.exited(1), .startFailed(status: 1, message: "zutto-session: the socket's folder can be used by others")),
        (.exited(126), .toolNotRunnable),
        (.exited(127), .toolMissing),
        (.exited(255), .hostNotReached(reason: "zutto-session: the socket's folder can be used by others")),
        (.cutShort, .hostNotReached(reason: "zutto-session: the socket's folder can be used by others")),
        (.unknown, .hostNotReached(reason: "zutto-session: the socket's folder can be used by others")),
    ])
    func startThatEndsAnyOtherWayFailedForThis(ending: RemoteEnding, failure: SessionLaunchError) {
        let said = "Warning: Permanently added 'playground' to the list of known hosts.\nzutto-session: the socket's folder can be used by others\n"

        #expect(RemoteStatus.failure(ofStart: ending, said: said) == failure)
    }

    /// When nothing came back from the machine, nothing is known of what the
    /// command did there.
    @Test func onlyAnEndOfSSHItselfLeavesOpenWhatTheCommandDid() {
        let ofSSH: [RemoteEnding] = [.exited(255), .cutShort, .unknown]
        let ofTheCommand: [RemoteEnding] = [.exited(0), .exited(64), .exited(69), .exited(73), .exited(75), .exited(127)]

        #expect(ofSSH.filter(RemoteStatus.isOfSSHItself) == ofSSH)
        #expect(ofTheCommand.filter(RemoteStatus.isOfSSHItself) == [])
    }

    // MARK: connect, for a session a tab had before

    /// The one status that says a session is gone: the machine answered, the program
    /// ran, and no session listens. A new session may take its place.
    @Test func machineThatAnsweredWithNoSuchSessionSaysThatItIsGone() {
        let loss = RemoteStatus.loss(ofConnect: .exited(69), greeted: false, isNew: false, said: "")

        #expect(loss == .unreachable)
        #expect(loss.saysTheSessionIsGone)
    }

    /// `connect` ends with success when its own input ends, and so does whatever a
    /// machine runs in its place. Before the session spoke that proves nothing about
    /// the session: it is not replaced, and one that is really gone answers 69 the
    /// next time.
    @Test func connectThatEndedWellBeforeTheSessionSpokeDoesNotSayThatItIsGone() {
        let loss = RemoteStatus.loss(ofConnect: .exited(0), greeted: false, isNew: false, said: "")

        #expect(loss == .connectionLost)
        #expect(!loss.saysTheSessionIsGone)
        #expect(loss.canBeTriedAgain)
    }

    @Test(arguments: [
        (RemoteEnding.exited(64), SessionLoss.couldNotReach(.toolTooOld)),
        (.exited(71), .couldNotReach(.remoteFailed(command: "connect", status: 71))),
        (.exited(75), .noAnswer),
        (.exited(77), .couldNotReach(.remoteFailed(command: "connect", status: 77))),
        (.exited(1), .couldNotReach(.remoteFailed(command: "connect", status: 1))),
        (.exited(126), .couldNotReach(.toolNotRunnable)),
        (.exited(127), .couldNotReach(.toolMissing)),
        (.exited(255), .couldNotReach(notReached)),
        (.cutShort, .couldNotReach(notReached)),
        (.unknown, .connectionLost),
    ])
    func everyOtherEndBeforeTheSessionSpokeLeavesASessionThatMayRun(ending: RemoteEnding, loss: SessionLoss) {
        let told = RemoteStatus.loss(ofConnect: ending, greeted: false, isNew: false, said: Self.sshSaid)

        #expect(told == loss)
        #expect(!told.saysTheSessionIsGone)
        #expect(told.leavesASessionNobodyCanSpeakTo)
    }

    // MARK: connect, for a session that was just started

    /// A session that was started just now and never spoke could not be started, as
    /// far as its tab goes, however its connection ended.
    @Test(arguments: [
        (RemoteEnding.exited(0), SessionLaunchError.remoteFailed(command: "connect", status: 0)),
        (.exited(64), .toolTooOld),
        (.exited(69), .remoteFailed(command: "connect", status: 69)),
        (.exited(75), .remoteFailed(command: "connect", status: 75)),
        (.exited(127), .toolMissing),
        (.exited(255), notReached),
        (.cutShort, notReached),
        (.unknown, notReached),
    ])
    func newSessionThatNeverSpokeCouldNotBeStarted(ending: RemoteEnding, failure: SessionLaunchError) {
        let told = RemoteStatus.loss(ofConnect: ending, greeted: false, isNew: true, said: Self.sshSaid)

        #expect(told == .couldNotStart(failure))
        #expect(!told.saysTheSessionIsGone)
    }

    // MARK: connect, after the session's hello

    @Test(arguments: [false, true])
    func connectThatEndedWellAfterTheSessionSpokeHadASessionThatEnded(isNew: Bool) {
        #expect(RemoteStatus.loss(ofConnect: .exited(0), greeted: true, isNew: isNew, said: "") == .sessionEnded)
    }

    /// Whatever else ended it, the session runs on, and no new one is started.
    @Test(arguments: [RemoteEnding.exited(255), .exited(69), .exited(1), .exited(127), .cutShort, .unknown])
    func anyOtherEndAfterTheSessionSpokeIsAConnectionThatWasLost(ending: RemoteEnding) {
        for isNew in [false, true] {
            let loss = RemoteStatus.loss(ofConnect: ending, greeted: true, isNew: isNew, said: Self.sshSaid)

            #expect(loss == .connectionLost)
            #expect(!loss.saysTheSessionIsGone)
        }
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

        #expect(RemoteStatus.loss(ofConnect: .exited(255), greeted: false, isNew: false, said: said) == .couldNotReach(.sessionsRefused))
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
        #expect(RemoteStatus.ofTheAgent(.couldNotReach(.toolMissing), on: .mac) == .couldNotReach(.agentMissing(.mac)))
        #expect(RemoteStatus.ofTheAgent(.couldNotReach(.toolTooOld), on: .linux) == .couldNotReach(.agentTooOld(.linux)))
        #expect(RemoteStatus.ofTheAgent(.connectionLost, on: .linux) == .connectionLost)
    }
}
