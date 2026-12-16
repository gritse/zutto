//
//  CopyDaemonGoneTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of another copy's daemon: where its socket is, by its build.

extension CopyDaemonGoneTests {
    @Test func copysSocketIsWhereItsDaemonListens() {
        let own = ProgramBuild(text: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
        let other = ProgramBuild(text: "c9b3f262f8a19080edcd4ea1c19cce07b052cd9b")
        let mine = DaemonSocket.path(of: .tests, agent: own, in: "/t/")

        #expect(DaemonSocket.path(ofCopy: other.text, besideDaemon: mine) == DaemonSocket.path(of: .tests, agent: other, in: "/t/"))
    }
}
