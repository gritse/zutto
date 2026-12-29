//
//  PushNamesTests.swift
//  ZuttoPushTests
//

import Foundation
import Testing
@testable import ZuttoPush

/// The names in and beside a message, by the values another program worked out, and the text
/// every key, secret and name is written as.
struct PushNamesTests {
    @Test func namesAreTheVectors() throws {
        #expect(PushVectors.all.names.count == 7)

        for names in PushVectors.all.names {
            let secret = try #require(PushSecret(text: names.secret))
            let id = secret.messageID(session: names.session, record: names.record, state: names.state, began: names.began)

            #expect(secret.names.withUnsafeBytes { Data($0) }.base64URL == names.namesKey)
            #expect(id == names.id)
            #expect(secret.topic(session: names.session) == names.topic)
        }
    }

    /// A letter that moves from one part into the next makes another name.
    @Test func partsAreToldApart() {
        let secret = PushSecret.random()

        #expect(
            secret.messageID(session: "ab", record: "c", state: "done", began: 1)
                != secret.messageID(session: "a", record: "bc", state: "done", began: 1)
        )
        #expect(
            secret.messageID(session: "a", record: "", state: "done1", began: 2)
                != secret.messageID(session: "a", record: "", state: "done", began: 12)
        )
    }

    @Test func namesHaveTheLengthsTheyAreSentWith() {
        let secret = PushSecret.random()

        #expect(secret.messageID(session: "a", record: "", state: "done", began: 1).count == 22)
        #expect(secret.topic(session: "a").count == 32)
    }

    // MARK: base64url

    @Test(arguments: [
        (Data(), ""),
        (Data([0xFB]), "-w"),
        (Data([0xFF, 0xFF]), "__8"),
        (Data([0, 1, 2]), "AAEC"),
        (Data([0xFB, 0xEF, 0xBE, 0xFF]), "----_w"),
    ])
    func bytesAreWrittenWithoutPadding(bytes: Data, text: String) {
        #expect(bytes.base64URL == text)
        #expect(Data(base64URL: text) == bytes)
    }

    @Test(arguments: ["-w==", "+w", "/w", "A", "AAECA", "AA EC", "ä"])
    func otherTextsAreNone(text: String) {
        #expect(Data(base64URL: text) == nil)
    }
}
