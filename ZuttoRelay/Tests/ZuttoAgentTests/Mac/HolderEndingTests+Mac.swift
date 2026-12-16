//
//  HolderEndingTests+Mac.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the agent's holders: a start that answers for itself.

extension HolderEndingTests {
    @Test func systemCanBeAskedForADisclaimedStart() {
        #expect(Platform.makesSessionsAnswerForThemselves)
    }
}
