//
//  WireHelloTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct WireHelloTests {
    private func hello(_ minVersion: Int, _ version: Int) -> WireHello {
        WireHello(version: version, minVersion: minVersion, features: [], emulator: "SwiftTerm")
    }

    @Test func equalVersionsAgreeOnTheirs() {
        #expect(hello(1, 1).agreedVersion(with: hello(1, 1)) == 1)
    }

    /// A newer app meets an older session, and a newer session an older app: either
    /// way they speak the newest version both have.
    @Test func newerSideSpeaksTheOlderSidesVersionWhenItStillHasIt() {
        #expect(hello(1, 3).agreedVersion(with: hello(1, 2)) == 2)
        #expect(hello(1, 2).agreedVersion(with: hello(1, 3)) == 2)
        #expect(hello(2, 5).agreedVersion(with: hello(1, 2)) == 2)
    }

    @Test func sidesWithoutACommonVersionDoNotAgree() {
        #expect(hello(3, 4).agreedVersion(with: hello(1, 2)) == nil)
        #expect(hello(1, 2).agreedVersion(with: hello(3, 4)) == nil)
    }

    @Test func thisBuildSpeaksVersionOneWithItsOwnEmulator() {
        #expect(WireHello.current.version == 1)
        #expect(WireHello.current.minVersion == 1)
        #expect(WireHello.current.features.isEmpty)
        #expect(WireHello.current.emulator == EmulatorIdentity.current)
        #expect(WireHello.current.agreedVersion(with: .current) == 1)
    }
}
