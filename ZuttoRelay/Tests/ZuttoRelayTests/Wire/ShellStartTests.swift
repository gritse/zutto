//
//  ShellStartTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How a start travels: what a window leaves out is not written, a start with all of
/// it is written as it always was, and both are read.
struct ShellStartTests {
    private func written(_ start: ShellStart) -> String {
        String(decoding: WireJSON.encode(start), as: UTF8.self)
    }

    private func read(_ json: String) throws -> ShellStart {
        try WireJSON.decode(ShellStart.self, from: Array(json.utf8))
    }

    /// A start that says all four is the same bytes as before the four could be
    /// left out, so a session from before reads a newer window on its own machine.
    @Test func startThatSaysEverythingIsWrittenAsItAlwaysWas() throws {
        let json = #"{"directory":"/Users/me","environment":["TERM=xterm-256color","LANG=en_US.UTF-8"],"executable":"/bin/zsh","name":"-zsh"}"#

        #expect(written(.sample) == json)
        #expect(try read(json) == .sample)
    }

    @Test func startThatSaysNothingIsAnEmptyObject() throws {
        #expect(written(ShellStart()) == "{}")
        #expect(try read("{}") == ShellStart())
    }

    @Test func whatIsLeftOutIsNotWritten() throws {
        let start = ShellStart(directory: "/srv/www", terminalEnvironment: ["TERM=xterm-256color"])
        let json = #"{"directory":"/srv/www","terminal_environment":["TERM=xterm-256color"]}"#

        #expect(written(start) == json)
        #expect(try read(json) == start)
    }

    @Test func nullIsReadAsLeftOut() throws {
        #expect(try read(#"{"executable":null,"environment":null,"name":null,"directory":null,"terminal_environment":null}"#) == ShellStart())
    }

    /// A newer window may say more.
    @Test func fieldThisBuildDoesNotKnowIsSkipped() throws {
        #expect(try read(#"{"name":"-zsh","umask":"022"}"#) == ShellStart(name: "-zsh"))
    }

    @Test func fieldOfTheWrongKindIsRefused() {
        #expect(throws: WireError.self) {
            try read(#"{"executable":7}"#)
        }
    }
}
