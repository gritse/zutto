//
//  PushVectors.swift
//  ZuttoPushTests
//

import Foundation
import Testing
@testable import ZuttoPush

/// The test values in `push-vectors.json` beside this file, which the tests of every app
/// that opens a message use, whatever it is written in: ten contents with the keys they are
/// for, each sealed by CryptoKit, by swift-crypto on Linux and by Bouncy Castle; messages
/// that must not open; and the names in and beside a message, worked out by a program that
/// has none of this code.
///
/// Every key in it was made for it. Bytes are base64url without padding.
nonisolated struct PushVectors: Decodable, Sendable {
    /// A content with the keys of the phone it is for.
    struct Case: Decodable, Sendable {
        let name: String
        let phonePrivateKey: String
        let phonePublicKey: String
        let secret: String
        let phone: UUID
        let content: String
    }

    /// The content of the case with this name, as a library sealed it.
    struct Message: Decodable, Sendable {
        let name: String
        let sealedBy: String
        let body: String
    }

    /// A body that does not open with the keys beside it, and why.
    struct MustFail: Decodable, Sendable, CustomTestStringConvertible {
        let why: String
        let phonePrivateKey: String
        let secret: String
        let phone: String
        let body: String

        var testDescription: String {
            why
        }
    }

    /// What the names are of one state of one record.
    struct Names: Decodable, Sendable {
        let secret: String
        let namesKey: String
        let session: String
        let record: String
        let state: String
        let began: Int
        let id: String
        let topic: String
    }

    let format: UInt8
    let info: String
    let paddedSize: Int
    let bodySize: Int
    let cases: [Case]
    let messages: [Message]
    let mustFail: [MustFail]
    let names: [Names]

    /// Read once. The tests built for Linux run on a machine without these sources: there
    /// `ZUTTO_PUSH_VECTORS` says where the file is.
    static let all: PushVectors = {
        let beside = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "push-vectors.json")
        let file = ProcessInfo.processInfo.environment["ZUTTO_PUSH_VECTORS"].map { URL(filePath: $0) } ?? beside
        let decoder = JSONDecoder()

        decoder.keyDecodingStrategy = .convertFromSnakeCase

        return try! decoder.decode(PushVectors.self, from: Data(contentsOf: file))
    }()
}

nonisolated extension PushVectors.Case {
    /// The phone's keys.
    var keys: PushKeys {
        get throws {
            try PushKeys(phone: phone, privateKey: #require(Data(base64URL: phonePrivateKey)), secret: #require(PushSecret(text: secret)))
        }
    }

    /// What the content is once it is filled up.
    var filled: Data {
        let bytes = Data(content.utf8)

        return bytes + Data(repeating: 0x20, count: PushSeal.contentSize - bytes.count)
    }
}
