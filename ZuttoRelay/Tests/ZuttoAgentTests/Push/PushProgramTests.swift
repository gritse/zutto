//
//  PushProgramTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the program that sends one message does before it sends it: reading it, and looking
/// for the certificates it needs.
struct PushProgramTests {
    /// What comes of these bytes on its input, and what it handed on.
    private static func run(_ input: Data, certificates: [String]?) async -> (PushAnswer, [PushMessage]) {
        var ends: [Int32] = [0, 0]
        let sending = FakePushSending(.taken)

        SystemByHand.pipe(&ends)
        _ = input.withUnsafeBytes { Platform.write(ends[1], $0.baseAddress, $0.count) }
        Platform.close(ends[1])

        return (await PushProgram.answer(from: ends[0], sender: sending, certificates: certificates), sending.sent)
    }

    private static func line(_ message: PushMessage) throws -> Data {
        try JSONEncoder().encode(message) + Data("\n".utf8)
    }

    @Test func messageIsHandedOn() async throws {
        let (answer, sent) = try await Self.run(Self.line(.sample()), certificates: nil)

        #expect(answer == .taken)
        #expect(sent == [.sample()])
    }

    @Test(arguments: ["", "\n", "{}\n", "no message\n", #"{"endpoint":"https://push.example"#])
    func whatIsNoMessageIsRefused(input: String) async {
        let (answer, sent) = await Self.run(Data(input.utf8), certificates: nil)

        #expect(answer == .refused("unreadable"))
        #expect(sent == [])
    }

    @Test func inputWithoutAnEndIsRefused() async {
        let (answer, sent) = await Self.run(Data(repeating: UInt8(ascii: " "), count: PushProgram.inputLimit + 1), certificates: nil)

        #expect(answer == .refused("unreadable"))
        #expect(sent == [])
    }

    /// The error of a try would be the one of an unknown authority, so it is not even tried.
    @Test func machineWithoutCertificatesSaysSo() async throws {
        let folder = try TemporaryFolder()
        let empty = folder.url.path + "/empty"
        let full = folder.url.path + "/full"

        try Data().write(to: URL(filePath: empty))
        try Data("-----BEGIN CERTIFICATE-----".utf8).write(to: URL(filePath: full))

        for files in [[], ["/nowhere/ca.crt"], [empty], [folder.url.path]] {
            let (answer, sent) = try await Self.run(Self.line(.sample()), certificates: files)

            #expect(answer == .noCertificates, "\(files)")
            #expect(sent == [])
        }

        let (answer, _) = try await Self.run(Self.line(.sample()), certificates: ["/nowhere/ca.crt", empty, full])

        #expect(answer == .taken)
    }

    /// Without HTTPS nothing needs one.
    @Test func certificatesAreForHTTPSAlone() async throws {
        let message = PushMessage.sample(for: try #require(URL(string: "http://127.0.0.1:1/")))
        let (answer, _) = try await Self.run(Self.line(message), certificates: [])

        #expect(answer == .taken)
    }
}
