//
//  PushSealTests.swift
//  ZuttoPushTests
//

import Foundation
import Testing
@testable import ZuttoPush

/// How a message is sealed and opened: with the messages other libraries sealed, with every
/// wrong key, secret, id and byte, and there and back.
struct PushSealTests {
    // MARK: The test values

    /// CryptoKit's, swift-crypto's and Bouncy Castle's messages alike.
    @Test func everyKeptMessageOpens() throws {
        let vectors = PushVectors.all

        #expect(vectors.messages.count == 30)

        for message in vectors.messages {
            let one = try #require(vectors.cases.first { $0.name == message.name })
            let body = try #require(Data(base64URL: message.body))

            #expect(body.count == PushSeal.bodySize)
            #expect(try PushSeal.open(body, with: one.keys) == one.filled, "\(message.sealedBy): \(message.name)")
        }
    }

    @Test(arguments: PushVectors.all.mustFail)
    func whatMustNotOpenDoesNot(wrong: PushVectors.MustFail) throws {
        let keys = try PushKeys(
            phone: #require(UUID(uuidString: wrong.phone)),
            privateKey: #require(Data(base64URL: wrong.phonePrivateKey)),
            secret: #require(PushSecret(text: wrong.secret))
        )
        let body = try #require(Data(base64URL: wrong.body))

        // An id in lowercase is the same UUID here, which is always written in uppercase:
        // it cannot be handed over wrong.
        guard wrong.phone == keys.phone.uuidString else {
            #expect(throws: Never.self) { try PushSeal.open(body, with: keys) }

            return
        }

        #expect(throws: PushSealError.self) { try PushSeal.open(body, with: keys) }
    }

    @Test func constantsAreTheVectors() {
        let vectors = PushVectors.all

        #expect(PushSeal.format == vectors.format)
        #expect(PushSeal.info == Data(vectors.info.utf8))
        #expect(PushSeal.contentSize == vectors.paddedSize)
        #expect(PushSeal.bodySize == vectors.bodySize)
    }

    // MARK: There and back

    @Test func whatIsSealedOpensAndHasOneSize() throws {
        let keys = PushKeys()

        for size in [0, 1, 700, PushSeal.contentSize] {
            let content = Data(repeating: UInt8(ascii: "x"), count: size)
            let body = try PushSeal.seal(content, for: keys.recipient)

            #expect(body.count == 2_162)
            #expect(body.first == 1)
            #expect(try PushSeal.open(body, with: keys) == content + Data(repeating: 0x20, count: PushSeal.contentSize - size))
        }
    }

    /// The agent's part goes through what is kept: a key as its 97 bytes, a secret as text.
    @Test func keptRecipientSealsForTheSamePhone() throws {
        let keys = PushKeys()
        let kept = try PushRecipient(
            phone: keys.phone,
            publicKey: keys.recipient.publicKeyBytes,
            secret: #require(PushSecret(text: keys.secret.text))
        )
        let keptKeys = try PushKeys(phone: keys.phone, privateKey: keys.privateKeyBytes, secret: keys.secret)

        #expect(try PushSeal.open(PushSeal.seal(Data("{}".utf8), for: kept), with: keptKeys).prefix(2) == Data("{}".utf8))
    }

    /// Two messages with one content have nothing in common.
    @Test func eachMessageHasAKeyOfItsOwn() throws {
        let keys = PushKeys()
        let one = try PushSeal.seal(Data("{}".utf8), for: keys.recipient)
        let other = try PushSeal.seal(Data("{}".utf8), for: keys.recipient)

        #expect(one.dropFirst().prefix(97) != other.dropFirst().prefix(97))
        #expect(one.suffix(2_064) != other.suffix(2_064))
    }

    @Test func contentThatIsTooLongIsNotSealed() {
        #expect(throws: PushSealError.contentTooLong) {
            try PushSeal.seal(Data(count: PushSeal.contentSize + 1), for: PushKeys().recipient)
        }
    }

    // MARK: What does not open

    /// One machine cannot write in another's name: a phone has other keys for each.
    @Test func messageForAnotherMachinesKeysDoesNotOpen() throws {
        let body = try PushSeal.seal(Data("{}".utf8), for: PushKeys().recipient)

        #expect(throws: PushSealError.notForThisPhone) { try PushSeal.open(body, with: PushKeys()) }
    }

    @Test func anotherFormatIsSaidAsSuch() throws {
        let keys = PushKeys()
        var body = try PushSeal.seal(Data("{}".utf8), for: keys.recipient)

        body[0] = 2

        #expect(throws: PushSealError.unknownFormat(2)) { try PushSeal.open(body, with: keys) }
    }

    @Test(arguments: [0, 1, 50, 98, 114, 115, 2_161])
    func bodyThatIsCutShortDoesNotOpen(size: Int) throws {
        let keys = PushKeys()
        let body = try PushSeal.seal(Data("{}".utf8), for: keys.recipient)

        #expect(throws: PushSealError.notForThisPhone) { try PushSeal.open(body.prefix(size), with: keys) }
    }

    /// Every part of a body counts: its temporary key, its text and its tag.
    @Test func oneOtherBitAnywhereDoesNotOpen() throws {
        let keys = PushKeys()
        let body = try PushSeal.seal(Data("{}".utf8), for: keys.recipient)

        for place in [1, 2, 50, 97, 98, 1_000, 2_145, 2_146, 2_161] {
            var changed = body

            changed[place] ^= 1

            #expect(throws: PushSealError.notForThisPhone, "byte \(place)") { try PushSeal.open(changed, with: keys) }
        }
    }

    // MARK: Keys

    /// The libraries take a secret of any length: this is where one is refused.
    @Test(arguments: [0, 16, 31, 33, 64])
    func secretOfAnotherLengthIsNone(size: Int) {
        #expect(PushSecret(Data(count: size)) == nil)
        #expect(PushSecret(text: Data(count: size).base64URL) == nil)
    }

    @Test func secretsAreNotTheSameAndSayNothingOfThemselves() {
        let secret = PushSecret.random()

        #expect(secret.bytes.count == 32)
        #expect(secret != .random())
        #expect("\(secret)" == "PushSecret")
        #expect(String(reflecting: secret) == "PushSecret")

        var dumped = ""

        dump(secret, to: &dumped)

        #expect(!dumped.contains("32 bytes"))
    }

    @Test func bytesThatAreNoPointAreNoKey() {
        let good = PushKeys().recipient.publicKeyBytes
        var off = good

        off[96] ^= 1

        for bytes in [Data(), good.dropLast(), good + [0], Data(count: 97), off] {
            #expect(throws: PushSealError.badKey) {
                try PushRecipient(phone: UUID(), publicKey: Data(bytes), secret: .random())
            }
        }

        #expect(throws: PushSealError.badKey) { try PushKeys(phone: UUID(), privateKey: Data(count: 47), secret: .random()) }
    }
}
