//
//  AgentOrderTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which copy of the agent keeps the catalog: the higher number first, then the copy
/// installed later; a folder's birth is when it was made, and stays so.
struct AgentOrderTests {
    @Test func higherNumberComesFirstThenTheLaterInstall() {
        #expect(AgentOrder(number: 2, installed: 1) > AgentOrder(number: 1, installed: 9))
        #expect(AgentOrder(number: 2, installed: 9) > AgentOrder(number: 2, installed: 1))
        #expect(!(AgentOrder(number: 2, installed: 5) > AgentOrder(number: 2, installed: 5)))
        #expect(AgentOrder(number: nil, installed: 5) == nil)
        #expect(AgentOrder(number: 3, installed: nil) == AgentOrder(number: 3, installed: 0))
    }
}
