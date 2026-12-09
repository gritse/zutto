//
//  ProcessInfoTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

struct ProcessInfoTests {
    /// The tests run inside the app. If the app stopped recognising that, launching it for
    /// a test run would bring back, and could overwrite, the person's real layout.
    @Test func appHostingTheTestsKnowsItIsRunningTests() {
        #expect(ProcessInfo.processInfo.isRunningTests)
    }
}
