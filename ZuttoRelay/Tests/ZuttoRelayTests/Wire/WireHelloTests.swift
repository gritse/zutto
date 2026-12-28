//
//  WireHelloTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

struct WireHelloTests {
    private func hello(
        _ minVersion: Int,
        _ version: Int,
        features: [String] = [],
        emulator: String = "SwiftTerm"
    ) -> WireHello {
        WireHello(version: version, minVersion: minVersion, features: features, emulator: emulator)
    }

    @Test func equalVersionsAgreeOnTheirs() {
        #expect(hello(1, 1).agreement(with: hello(1, 1))?.version == 1)
    }

    /// A newer app meets an older session, and a newer session an older app: either
    /// way they speak the newest version both have.
    @Test func newerSideSpeaksTheOlderSidesVersionWhenItStillHasIt() {
        #expect(hello(1, 3).agreement(with: hello(1, 2))?.version == 2)
        #expect(hello(1, 2).agreement(with: hello(1, 3))?.version == 2)
        #expect(hello(2, 5).agreement(with: hello(1, 2))?.version == 2)
    }

    @Test func sidesWithoutACommonVersionDoNotAgree() {
        #expect(hello(3, 4).agreement(with: hello(1, 2)) == nil)
        #expect(hello(1, 2).agreement(with: hello(3, 4)) == nil)
    }

    // MARK: What two sides have in common

    /// A feature counts when both sides name it, and nothing fails over one that only
    /// one side has.
    @Test func featuresAreTheOnesBothSidesName() {
        let agreement = hello(1, 1, features: ["paint-1", "images"]).agreement(with: hello(1, 1, features: ["sound", "paint-1"]))

        #expect(agreement == WireAgreement(version: 1, features: ["paint-1"], sameEmulator: true))
    }

    /// The same either way round: each side works it out by itself.
    @Test func bothSidesWorkOutTheSameAgreement() {
        let app = hello(1, 3, features: ["paint-1", "images"], emulator: "SwiftTerm+a")
        let session = hello(1, 2, features: ["paint-1"], emulator: "SwiftTerm+b")

        #expect(app.agreement(with: session) == session.agreement(with: app))
        #expect(app.agreement(with: session) == WireAgreement(version: 2, features: ["paint-1"], sameEmulator: false))
    }

    /// A side that names no emulator reads the output with nobody's, also when the
    /// other names none either.
    @Test func emulatorThatIsNotNamedIsEqualToNone() {
        #expect(hello(1, 1, emulator: "").agreement(with: hello(1, 1, emulator: ""))?.sameEmulator == false)
    }

    /// A paint's fingerprint means the same on both sides only between equal
    /// emulators that paint by the same revision.
    @Test(arguments: [
        (["paint-2"], ["paint-2"], "SwiftTerm+a", true),
        (["paint-2"], ["paint-2"], "SwiftTerm+b", false),
        (["paint-2"], ["paint-1"], "SwiftTerm+a", false),
        (["paint-1"], ["paint-1"], "SwiftTerm+a", false),
        (["paint-2"], [], "SwiftTerm+a", false),
        ([], [], "SwiftTerm+a", false),
    ])
    func paintsAreComparedBetweenEqualEmulatorsOfTheSamePaintRevision(
        ours: [String],
        theirs: [String],
        emulator: String,
        expected: Bool
    ) {
        let agreement = hello(1, 1, features: ours, emulator: "SwiftTerm+a").agreement(with: hello(1, 1, features: theirs, emulator: emulator))

        #expect(agreement?.comparesPaints == expected)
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
        #expect(short.agreement(with: .current) == WireAgreement(version: 1, features: [], sameEmulator: false))
    }

    @Test func helloWithWhatThisBuildDoesNotKnowIsRead() throws {
        let newer = try hello(#"{"version":2,"min_version":1,"features":["images"],"emulator":"SwiftTerm","windows":3}"#)

        #expect(newer == WireHello(version: 2, minVersion: 1, features: ["images"], emulator: "SwiftTerm"))
    }

    /// A window that names no number takes no pictures, as one from before there was
    /// a number, and a session sends no more than its own most, whatever is named.
    @Test(arguments: [
        ("", 0),
        (#","picture_bytes":0"#, 0),
        (#","picture_bytes":-1"#, 0),
        (#","picture_bytes":2097152"#, 2_097_152),
        (#","picture_bytes":8388608"#, 8_388_608),
        (#","picture_bytes":8388609"#, 8_388_608),
        (#","picture_bytes":9223372036854775807"#, 8_388_608),
    ])
    func picturesAreTakenUpToTheMostASessionSends(field: String, expected: Int) throws {
        #expect(try hello(#"{"version":1,"min_version":1"# + field + "}").takenPictureBytes == expected)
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

    /// The ways SwiftTerm words its name (`Terminal.xtVersionIdentity`), with a tag, a
    /// branch, a commit or none of them, and what is another terminal's.
    @Test(arguments: [
        ("SwiftTerm 1.99.6-hangar.15+1.99.6-hangar.15:", true),
        ("SwiftTerm 2.0.0:", true),
        ("SwiftTerm+21d5ded0979a:", true),
        ("SwiftTerm-main+21d5ded0979a:", true),
        ("SwiftTerm:", true),
        ("SwiftTerm", true),
        ("", false),
        ("unknown", false),
        ("ghostty 1.3.1", false),
        ("SwiftTermite 1.0", false),
        ("NotSwiftTerm 1.0", false),
        ("ghostty (as SwiftTerm)", false),
    ])
    func windowIsKnownToReadWithSwiftTermByItsEmulatorsName(emulator: String, expected: Bool) {
        #expect(hello(1, 1, emulator: emulator).readsWithSwiftTerm == expected)
    }

    @Test func thisBuildSpeaksVersionOneWithItsOwnEmulator() {
        #expect(WireHello.current.readsWithSwiftTerm)
        #expect(WireHello.current.version == 1)
        #expect(WireHello.current.minVersion == 1)
        #expect(WireHello.current.features == ["paint-2", "host-shell-1"])
        #expect(WireHello.current.emulator == EmulatorIdentity.current)
        #expect(WireHello.current.agreement(with: .current)?.version == 1)
        #expect(WireHello.current.agreement(with: .current)?.comparesPaints == true)
    }
}
