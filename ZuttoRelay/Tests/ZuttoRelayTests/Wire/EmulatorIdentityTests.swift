//
//  EmulatorIdentityTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Escape sequences are written with `\u{1B}` for `ESC`.
struct EmulatorIdentityTests {
    @Test func identityNamesSwiftTerm() {
        #expect(EmulatorIdentity.current.hasPrefix("SwiftTerm"))
        #expect(EmulatorIdentity.current.hasSuffix(":"))
    }

    /// The identity is what a program in a tab on the relay is answered.
    @Test func identityIsWhatTheHeadlessTerminalAnswersAProgram() {
        let (_, answers) = RelayScreen().read(Array("\u{1B}[>q".utf8)[...])

        #expect(String(decoding: answers, as: UTF8.self) == "\u{1B}P>|\(EmulatorIdentity.current)\u{1B}\\")
    }

    /// Without the commit, two builds of SwiftTerm could not be told apart.
    @Test func identityCarriesTheCommitSwiftTermWasBuiltFrom() {
        #expect(EmulatorIdentity.current.contains("+"))
    }
}
