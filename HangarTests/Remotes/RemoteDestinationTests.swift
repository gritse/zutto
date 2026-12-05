//
//  RemoteDestinationTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What is taken as where `ssh` connects, and what is refused before `ssh` ever sees it.
struct RemoteDestinationTests {
    @Test(arguments: ["playground", "me@host", "ssh://me@host:2222", "me@2001:db8::1", "build-box"])
    func whatSSHTakesAsADestinationIsTakenAsWritten(text: String) throws {
        #expect(try RemoteDestination(text).text == text)
    }

    @Test func blanksAroundADestinationAreDropped() throws {
        #expect(try RemoteDestination("  me@host\n").text == "me@host")
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func destinationOfNothingButBlanksIsRefused(text: String) {
        #expect(throws: RemoteDestination.Rejection.empty) {
            try RemoteDestination(text)
        }
    }

    @Test(arguments: ["-oProxyCommand=x", "-", "  -l root"])
    func destinationThatWouldBeAnOptionIsRefused(text: String) {
        #expect(throws: RemoteDestination.Rejection.startsWithDash) {
            try RemoteDestination(text)
        }
    }

    @Test(arguments: ["host -p 22", "me@host\nother", "host\tname", "host\u{A0}name", "host\u{1B}[0m", "host\u{0}"])
    func destinationWithABlankOrAControlCharacterInItIsRefused(text: String) {
        #expect(throws: RemoteDestination.Rejection.hasWhitespace) {
            try RemoteDestination(text)
        }
    }
}
