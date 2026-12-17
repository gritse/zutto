//
//  RemoteSessionLauncherTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// What the launcher that attaches tabs to their sessions on other machines logs. Its
/// attaching, against a real agent, is in `RemoteAgentChannelTests`, and the shared
/// connection it rides in `SSHConnectionTests`.
struct RemoteSessionLauncherTests {
    /// What the log calls an error: what somebody has to mend, and a new tab that
    /// did not come up. A machine that went away, a connection that was lost and a
    /// session that is gone are what working on another machine brings, and are noted.
    @Test func onlyWhatThePersonHasToMendIsLoggedAsAnError() {
        let wrong: [SessionLoss] = [
            .couldNotStart(.agentMissing(.linux)), .couldNotReach(.agentTooOld(.linux)), .couldNotReach(.agentMissing(.mac)),
            .couldNotReach(.remoteFailed(command: "connect", status: 71)), .couldNotStart(.startFailed(status: 69, message: "")),
            .couldNotStart(.hostNotReached(reason: "")), .protocolError, .otherVersion,
        ]
        let ordinary: [SessionLoss] = [
            .connectionLost, .noAnswer, .unreachable, .sessionEnded, .replaced,
            .couldNotReach(.hostNotReached(reason: "ssh: no route")),
        ]

        #expect(wrong.filter(RemoteSessionLauncher.isSomethingWrong) == wrong)
        #expect(ordinary.filter(RemoteSessionLauncher.isSomethingWrong) == [])
    }
}
