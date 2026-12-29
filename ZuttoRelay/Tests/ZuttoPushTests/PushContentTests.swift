//
//  PushContentTests.swift
//  ZuttoPushTests
//

import Foundation
import Testing
@testable import ZuttoPush

/// What a message says, as it is written and as it is read.
struct PushContentTests {
    private static let full = PushContent(
        id: "AAECAwQFBgcICQoLDA0ODw",
        at: 1_798_570_000_000,
        kind: .blocked,
        session: "8F3A0C52-6B1D-4E7F-9A20-3C5D7E9F1A2B",
        workspace: "0C1D2E3F-4A5B-4C6D-8E7F-90A1B2C3D4E5",
        catalog: "6B1F0000-1111-4222-8333-444455556666",
        app: "claude-code",
        tab: "fix login",
        workspaceName: "api/v2",
        began: 1_798_569_990_000,
        waiting: 2
    )

    /// The words and types of the fields are for good.
    @Test func contentIsWrittenAsItIsForGood() throws {
        let keys = PushKeys()
        let opened = try PushSeal.open(Self.full.sealed(for: keys.recipient), with: keys)
        let text = String(decoding: opened, as: UTF8.self).trimmingCharacters(in: .whitespaces)

        #expect(text == #"{"app":"claude-code","at":1798570000000,"began":1798569990000,"# +
            #""catalog":"6B1F0000-1111-4222-8333-444455556666","id":"AAECAwQFBgcICQoLDA0ODw","in":"api/v2","kind":"blocked","# +
            #""session":"8F3A0C52-6B1D-4E7F-9A20-3C5D7E9F1A2B","tab":"fix login","v":1,"waiting":2,"# +
            #""workspace":"0C1D2E3F-4A5B-4C6D-8E7F-90A1B2C3D4E5"}"#)
    }

    @Test func whatIsSealedIsRead() throws {
        let keys = PushKeys()
        let test = PushContent(id: "x", at: 1, kind: .test)

        #expect(try PushContent(opening: Self.full.sealed(for: keys.recipient), with: keys) == Self.full)
        #expect(try PushContent(opening: test.sealed(for: keys.recipient), with: keys) == test)
    }

    /// Every message of the test values is one, with the unknown word and the unknown
    /// fields of one of them.
    @Test func everyKeptMessageIsRead() throws {
        for message in PushVectors.all.messages {
            let one = try #require(PushVectors.all.cases.first { $0.name == message.name })
            let content = try PushContent(opening: #require(Data(base64URL: message.body)), with: one.keys)

            #expect(content.id == "AAECAwQFBgcICQoLDA0ODw")
            #expect(content.at == 1_798_570_000_000)

            if message.name == "unknown kind and unknown fields" {
                #expect(content.kind == PushKind(rawValue: "sleeping"))
            }
        }
    }

    /// The fullest a content can be: each text of quotes, which are written twice.
    @Test func longestTextsFit() throws {
        var longest = Self.full

        longest.tab = String(repeating: "\"", count: PushContent.textBytes)
        longest.workspaceName = String(repeating: "\\", count: PushContent.textBytes)
        longest.app = String(repeating: "a", count: 32)
        longest.at = .max
        longest.began = .max
        longest.waiting = .max

        let keys = PushKeys()

        #expect(try PushContent(opening: longest.sealed(for: keys.recipient), with: keys) == longest)
    }

    // MARK: What is no message

    @Test(arguments: [
        "", "[]", "null", #"{"v":2,"id":"x","at":1,"kind":"done"}"#, #"{"id":"x","at":1,"kind":"done"}"#,
        #"{"v":1,"at":1,"kind":"done"}"#, #"{"v":1,"id":"x","at":"1","kind":"done"}"#, #"{"v":1,"id":"x","at":1}"#,
    ])
    func whatIsNoMessageIsUnreadable(text: String) throws {
        let keys = PushKeys()
        let body = try PushSeal.seal(Data(text.utf8), for: keys.recipient)

        #expect(throws: PushSealError.unreadable) { try PushContent(opening: body, with: keys) }
    }

    /// A message of another machine's is not taken for one that cannot be read.
    @Test func messageThatDoesNotOpenSaysSo() throws {
        let body = try Self.full.sealed(for: PushKeys().recipient)

        #expect(throws: PushSealError.notForThisPhone) { try PushContent(opening: body, with: PushKeys()) }
    }
}
