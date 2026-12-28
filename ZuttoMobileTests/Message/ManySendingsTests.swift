//
//  ManySendingsTests.swift
//  ZuttoMobileTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// Messages with a file, sent one after the other to a made-up machine: after each the field is
/// free again. SwiftUI leaves out changes that come many in a frame, and a screen that waited
/// for one stayed locked, grey and with a message that was sent, two to twelve times in sixty.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(5)))
struct ManySendingsTests {
    /// What is on screen while they go.
    enum Place: CaseIterable {
        case page

        /// The page is behind its card, drawn without a notice.
        case cards

        /// The page went as the message was sent: it fails, as its tab is not open any more.
        case list
    }

    @Observable
    final class Screen {
        var place = Place.page
    }

    private struct Shown: View {
        let screen: Screen
        let terminal: TabTerminal
        let drafts: MessageDrafts

        var body: some View {
            if screen.place == .list {
                Text("The list")
            } else {
                TerminalPage(
                    terminal: terminal,
                    style: .standard,
                    pictures: TerminalPictures(),
                    drafts: drafts,
                    isLeaving: screen.place == .cards
                )
            }
        }
    }

    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    /// A tab in which Claude Code runs, and a shell.
    @Test(arguments: Place.allCases, [true, false])
    func fieldIsFreeAfterEachMessage(on place: Place, runsClaudeCode: Bool) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        defer { try? FileManager.default.removeItem(at: folder) }

        let store = ZuttoStore.preview()
        let tab = try #require(store.machines.first?.workspaces?.flatMap(\.tabs).first { $0.runsClaudeCode == runsClaudeCode && $0.takesChanges })
        let terminal = store.terminal(for: tab.id)
        let drafts = MessageDrafts()
        let screen = Screen()
        let hosted = try HostedScreen(Shown(screen: screen, terminal: terminal, drafts: drafts).environment(store))

        defer { hosted.close() }

        #expect(await eventually { terminal.takesInput })
        drafts[tab.id].open()

        for round in 0..<20 {
            // Each fifth has a file that cannot be read any more.
            let fails = round % 5 == 4
            let file = folder.appending(path: "\(round).png")

            if !fails {
                try Data(repeating: 7, count: 200_000).write(to: file)
            }

            drafts[tab.id].write("look \(round)")
            drafts[tab.id].attach(DraftAttachment(id: UUID(), state: .ready(MessageAttachment(file: file, name: "\(round).png"))))

            #expect(drafts.send(to: terminal))
            #expect(drafts[tab.id].isLocked)
            screen.place = place

            #expect(await eventually(within: .seconds(10)) { !drafts[tab.id].isLocked }, "\(round) stayed locked")

            let isSent = drafts[tab.id].isEmpty

// The page of a shell may go a moment too late to stop it.
            if place != .list || isSent {
                #expect(isSent == !fails, "\(round): \(drafts[tab.id].note.map { String(localized: $0.text) } ?? "-")")
            }
            #expect(terminal.sending == nil)

            screen.place = .page
            #expect(await eventually { terminal.takesInput })

            // What was not sent is in the field, with why, and is given up here.
            if !isSent {
                #expect(drafts[tab.id].note?.isWarning == true)
                drafts[tab.id].attachments.forEach { drafts[tab.id].remove($0.id) }
                drafts[tab.id].write("")
            }
        }
    }
}
