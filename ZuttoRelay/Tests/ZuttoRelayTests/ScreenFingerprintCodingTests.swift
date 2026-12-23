//
//  ScreenFingerprintCodingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A fingerprint as it is written into a message.
struct ScreenFingerprintCodingTests {
    private static func fingerprint(_ json: String) throws -> ScreenFingerprint {
        try JSONDecoder().decode(ScreenFingerprint.self, from: Data(json.utf8))
    }

    private static func json(_ fingerprint: ScreenFingerprint) throws -> String {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys]

        return String(decoding: try encoder.encode(fingerprint), as: UTF8.self)
    }

    private static let whole = """
    {"alternate_screen":"0000000000000002","colors":"00000000000000ff","cursor":"0123456789abcdef",\
    "modes":"0000000000000000","screen":"ffffffffffffffff"}
    """

    /// Every number takes 16 digits, the largest and zero alike.
    @Test func numbersAreWrittenAsSixteenHexadecimalDigits() throws {
        var fingerprint = try Self.fingerprint(Self.whole)

        #expect(fingerprint.screen == .max)
        #expect(fingerprint.alternateScreen == 2)
        #expect(fingerprint.cursor == 0x0123_4567_89AB_CDEF)
        #expect(fingerprint.modes == 0)
        #expect(fingerprint.colors == 255)
        #expect(try Self.json(fingerprint) == Self.whole)

        fingerprint.alternateScreen = nil

        #expect(try Self.fingerprint(Self.json(fingerprint)) == fingerprint)
    }

    /// No full-screen program: the screen it would draw on is left out, not `null`.
    @Test func screenOfAFullScreenProgramIsAbsentWhileThereIsNone() throws {
        var fingerprint = try Self.fingerprint(Self.whole)

        fingerprint.alternateScreen = nil

        #expect(try !Self.json(fingerprint).contains("alternate_screen"))
    }

    @Test(arguments: ["ff", "+00000000000000f", "000000000000000g", "00000000000000000"])
    func numberThatIsNotSixteenDigitsIsRefused(text: String) {
        let json = Self.whole.replacingOccurrences(of: "ffffffffffffffff", with: text)

        #expect(throws: DecodingError.self) {
            try Self.fingerprint(json)
        }
    }

    /// A JSON number is not taken for one: it may have lost digits on its way.
    @Test func numberThatIsNotATextIsRefused() {
        let json = Self.whole.replacingOccurrences(of: "\"ffffffffffffffff\"", with: "255")

        #expect(throws: DecodingError.self) {
            try Self.fingerprint(json)
        }
    }

    /// The names in a message are identifiers, and the words for the log are apart.
    @Test func partsHaveANameForAMessageAndWordsForTheLog() {
        #expect(ScreenFingerprint.Part.allCases.map(\.rawValue) == ["screen", "alternate_screen", "cursor", "modes", "colors"])
        #expect(ScreenFingerprint.Part.alternateScreen.name == "the screen of the full-screen program")
    }
}
