//
//  RemoteDestinationTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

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

    /// A dash with a mark on it, or joined to what follows, is one character of its
    /// own to Swift. To `ssh` the text still starts with the byte of a dash.
    @Test(arguments: ["-\u{301}oProxyCommand=x", "-\u{200D}oProxyCommand=x", "-\u{200C}oProxyCommand=x", "-\u{FE0F}oProxyCommand=x"])
    func dashThatSomethingIsJoinedToIsStillADash(text: String) {
        #expect(throws: RemoteDestination.Rejection.startsWithDash) {
            try RemoteDestination(text)
        }
    }

    @Test(arguments: ["host -p 22", "me@host\nother", "host\tname", "host\u{A0}name", "host\u{1B}[0m", "host\u{0}"])
    func destinationWithABlankOrAControlCharacterInItIsRefused(text: String) {
        #expect(throws: RemoteDestination.Rejection.hasBlankOrControlCharacter) {
            try RemoteDestination(text)
        }
    }
}
