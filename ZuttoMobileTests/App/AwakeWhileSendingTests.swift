//
//  AwakeWhileSendingTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// The phone does not lock itself while files are on their way, and does again at every end.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AwakeWhileSendingTests {
    private let messages = Messages(files: MessageFiles(folder: URL(filePath: "/nowhere")))
    private let tabs = ["one", "two"].map { WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: $0) }

    private func begin(_ tab: WorkspaceTab.ID) throws -> Message.ID {
        messages.write("look", with: [MessageAttachment(file: URL(filePath: "/nowhere/a.png"), name: "a.png")], in: tab)

        let id = try #require(messages.inField(of: tab)?.id)

        messages.begin(id, in: tab)
        messages.follow(id, of: tab, .uploading(file: 0, of: 1, part: 0))

        return id
    }

    @Test(arguments: [MessageSending.sent(pressedReturn: true), .failed(SendingFailure(.lost)), nil])
    func phoneMayLockItselfAgainHoweverAMessageEnded(end: MessageSending?) async throws {
        var said: [Bool] = []
        let following = Task { await AwakeWhileSending.follow(messages) { said.append($0) } }

        defer { following.cancel() }

        #expect(await eventually { said == [false] })

        let one = try begin(tabs[0])
        let two = try begin(tabs[1])

        #expect(await eventually { said == [false, true] })

        // The steps say nothing, nor does the end of one of two.
        messages.follow(one, of: tabs[0], .uploading(file: 0, of: 1, part: 0.5))
        messages.follow(one, of: tabs[0], end)
        try await Task.sleep(for: .milliseconds(200))
        #expect(said.last == true)

        messages.follow(two, of: tabs[1], .pasting)
        messages.follow(two, of: tabs[1], end)

        #expect(await eventually { said.last == false })
        #expect(!messages.isSending)
    }

    @Test func aTabThatIsGoneKeepsNoPhoneAwake() throws {
        _ = try begin(tabs[0])
        #expect(messages.isSending)

        _ = messages.forget { _, _ in true }
        #expect(!messages.isSending)
    }
}
