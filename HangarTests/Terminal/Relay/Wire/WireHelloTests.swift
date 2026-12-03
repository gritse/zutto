//
//  WireHelloTests.swift
//  HangarTests
//

import Foundation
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

    // MARK: As a message

    private func hello(_ json: String) throws -> WireHello {
        try JSONDecoder().decode(WireHello.self, from: Data(json.utf8))
    }

    /// The versions are what the two sides agree by. A peer that names no features
    /// and no emulator has none, and is spoken to.
    @Test func helloNeedsOnlyItsVersions() throws {
        let short = try hello(#"{"version":2,"min_version":1}"#)

        #expect(short == WireHello(version: 2, minVersion: 1, features: [], emulator: ""))
        #expect(short.agreedVersion(with: .current) == 1)
    }

    @Test func helloWithWhatThisBuildDoesNotKnowIsRead() throws {
        let newer = try hello(#"{"version":2,"min_version":1,"features":["images"],"emulator":"SwiftTerm","windows":3}"#)

        #expect(newer == WireHello(version: 2, minVersion: 1, features: ["images"], emulator: "SwiftTerm"))
    }

    @Test(arguments: [#"{"version":1}"#, #"{"min_version":1}"#, #"{"version":"1","min_version":1}"#])
    func helloWithoutBothVersionsIsRefused(json: String) {
        #expect(throws: DecodingError.self) {
            try hello(json)
        }
    }

    /// Every name a message is told apart by, as it travels: renaming a case in the
    /// code must not change one of these.
    @Test func namesThatTravelAreWrittenOut() {
        #expect(WindowMessage.Kind.clearProgramStatus.rawValue == "clear_program_status")
        #expect([WindowMessage.Kind.hello, .start, .resize, .restyle, .attach, .detach, .terminate].map(\.rawValue)
            == ["hello", "start", "resize", "restyle", "attach", "detach", "terminate"])
        #expect([SessionMessage.Kind.hello, .processes, .failedToStart, .exited, .painted, .detached, .title, .programStatus, .alternateScreen]
            .map(\.rawValue)
            == ["hello", "processes", "failed_to_start", "exited", "painted", "detached", "title", "program_status", "alternate_screen"])
        #expect([RelayProgramStatus.State.idle, .working, .done, .blocked, .error].map(\.rawValue)
            == ["idle", "working", "done", "blocked", "error"])
    }

    @Test func thisBuildSpeaksVersionOneWithItsOwnEmulator() {
        #expect(WireHello.current.version == 1)
        #expect(WireHello.current.minVersion == 1)
        #expect(WireHello.current.features.isEmpty)
        #expect(WireHello.current.emulator == EmulatorIdentity.current)
        #expect(WireHello.current.agreedVersion(with: .current) == 1)
    }
}
