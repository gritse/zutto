//
//  PushPhoneTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoPush
@testable import ZuttoRelay

/// What a phone hands over is looked through before it is kept: a phone that made a mistake
/// is told which field, and never what was in it.
struct PushPhoneTests {
    private static func refusal(_ change: (inout CatalogPush) -> Void) -> String? {
        var push = PushPhoneBench().push()

        change(&push)

        do throws(PushPhone.Refusal) {
            _ = try PushPhone(push)

            return nil
        } catch {
            return error.message
        }
    }

    @Test func goodOneIsTaken() throws {
        let bench = PushPhoneBench()
        let phone = try PushPhone(bench.push())

        #expect(phone.id == bench.id)
        #expect(phone.name == "Test iPhone")
        #expect(phone.recipient.publicKeyBytes == bench.keys.recipient.publicKeyBytes)
    }

    /// One phone, however its id is written.
    @Test func idHasOneSpelling() throws {
        let bench = PushPhoneBench()
        var push = bench.push()

        push.phone = bench.id.lowercased()
        #expect(try PushPhone(push).id == bench.id)
        #expect(try PushPhone(push) == PushPhone(bench.push()))
    }

    @Test func eachWrongFieldIsNamed() {
        #expect(Self.refusal { $0.phone = "iPhone" }?.hasPrefix("phone") == true)
        #expect(Self.refusal { $0.phone = nil }?.hasPrefix("phone") == true)
        #expect(Self.refusal { $0.name = String(repeating: "a", count: 97) }?.contains("name") == true)
        #expect(Self.refusal { $0.name = String(repeating: "a", count: 96) } == nil)
        #expect(Self.refusal { $0.name = nil } == nil)
        #expect(Self.refusal { $0.scheme = "hpke-x25519" }?.contains(CatalogPush.hpkeP384) == true)
        #expect(Self.refusal { $0.scheme = nil }?.contains(CatalogPush.hpkeP384) == true)
        #expect(Self.refusal { $0.key = "AAEC" }?.hasPrefix("key") == true)
        #expect(Self.refusal { $0.key = "?" }?.hasPrefix("key") == true)
        #expect(Self.refusal { $0.secret = "AAEC" }?.hasPrefix("secret") == true)
        #expect(Self.refusal { $0.address = "AAEC" }?.hasPrefix("address") == true)
        #expect(Self.refusal { $0.address = PushMessage.sampleAddress + "=" }?.hasPrefix("address") == true)
        #expect(Self.refusal { $0.states = nil }?.hasPrefix("states") == true)
        #expect(Self.refusal { $0.states = [] } == nil)
        #expect(Self.refusal { $0.states = [String(repeating: "a", count: 33)] }?.hasPrefix("states") == true)
        #expect(Self.refusal { $0.states = [String](repeating: "a", count: 17) }?.hasPrefix("states") == true)
    }

    @Test(arguments: [
        "http://push.example/v1/push",
        "https:///v1/push",
        "https://me@push.example/v1/push",
        "https://me:word@push.example/v1/push",
        "push.example",
        "",
        "https://push.example/" + String(repeating: "a", count: 1_000),
    ])
    func endpointThatIsNoneIsRefused(endpoint: String) {
        #expect(Self.refusal { $0.endpoint = endpoint }?.hasPrefix("endpoint") == true)
    }

    /// The name ends in the log, where a line's end would make a line of its own.
    @Test func nameHasNoControlCharacters() throws {
        var push = PushPhoneBench().push()

        push.name = "my\nphone\u{1B}"
        #expect(try PushPhone(push).name == "myphone")
    }

    /// No refusal repeats what was handed over.
    @Test func refusalSaysNothingSecret() {
        let secret = "c2VjcmV0"

        for message in [
            Self.refusal { $0.key = secret },
            Self.refusal { $0.secret = secret },
            Self.refusal { $0.address = secret },
            Self.refusal { $0.endpoint = "http://" + secret },
        ] {
            #expect(message?.contains(secret) == false)
        }
    }

    @Test func phoneIsNotPrinted() throws {
        let phone = try PushPhone(PushPhoneBench().push())

        #expect("\(phone) \(String(reflecting: phone)) \([phone])".contains("PushPhone"))
        #expect(!"\(phone) \(String(reflecting: phone)) \([phone])".contains(phone.address))
        #expect(Mirror(reflecting: phone).children.isEmpty)
    }

    @Test func anotherWayIsOneThatChangesWhereOrHowItGoes() throws {
        let bench = PushPhoneBench()
        let phone = try PushPhone(bench.push())
        var renamed = bench.push(states: ["done"], delay: 60)
        var moved = bench.push()

        renamed.name = "Another name"
        moved.address = Data(repeating: 9, count: 32).base64URL

        #expect(try !PushPhone(renamed).isReachedOtherwise(than: phone))
        #expect(try PushPhone(moved).isReachedOtherwise(than: phone))
    }
}
