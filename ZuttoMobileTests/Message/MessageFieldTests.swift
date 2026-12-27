//
//  MessageFieldTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile

/// The field for a message, with the system's keyboard: what is in it once a message was sent,
/// in whatever state its last words were.
@MainActor
@Suite(.timeLimit(.minutes(3)), .serialized)
struct MessageFieldTests {
    /// The bar of a tab, and what the tests need of its field.
    private struct Bar: View {
        let terminal: TabTerminal
        let drafts: MessageDrafts
        let field: MessageFieldHandle

        var body: some View {
            Spacer()

            MessageBar(terminal: terminal, drafts: drafts, field: field)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// How the words in the field came there last.
    enum Words: CaseIterable {
        case typed

        /// They are still proposed, and underlined: a dictation, or a keyboard that composes.
        case marked

        /// They were proposed, and are not any more, which SwiftUI's own field does not hear
        /// of: a dictation that ends as Send is tapped.
        case justUnmarked
    }

    /// Four lines.
    private static let dictated = String(repeating: "word after word ", count: 8)

    private let terminal = TabTerminal.preview()
    private let drafts = MessageDrafts()
    private let field = MessageFieldHandle()

    private func open() async throws -> (HostedScreen, MessageTextView) {
        drafts[terminal.id].open()

        let screen = try HostedScreen(Bar(terminal: terminal, drafts: drafts, field: field).environment(ZuttoStore.preview()))

        // The person opened it: it has the keyboard as it comes.
        #expect(await eventually { screen.view(MessageTextView.self)?.isFirstResponder == true })

        return (screen, try #require(screen.view(MessageTextView.self)))
    }

    private func put(_ words: Words, into view: MessageTextView) {
        guard words != .typed else {
            view.insertText(Self.dictated)

            return
        }

        view.setMarkedText(Self.dictated, selectedRange: NSRange(location: Self.dictated.utf16.count, length: 0))

        if words == .justUnmarked {
            view.unmarkText()
        }
    }

    @Test(arguments: Words.allCases)
    func messageThatWasSentLeavesAnEmptyFieldOfOneLineWithTheKeyboard(_ words: Words) async throws {
        let (screen, view) = try await open()

        defer { screen.close() }

        let line = view.bounds.height

        put(words, into: view)

        #expect(await eventually { view.bounds.height > line * 2 })

        let moves = KeyboardMoves()

        #expect(drafts.send(from: field, to: terminal))

        // At once, as the next word may come right behind it.
        #expect(view.text.isEmpty)
        #expect(view.isFirstResponder)
        #expect(await eventually { view.bounds.height == line })

        // It would go down and up again under the finger at each message.
        #expect(moves.away == 0)

        // The end of a dictation can come late, and is the next message's.
        view.insertText("late words")

        #expect(drafts[terminal.id].text == "late words")
        #expect(view.text == "late words")
    }

    /// What is sent is all that stands in the field at the tap.
    @Test(arguments: Words.allCases)
    func wordsThatAreStillProposedAreSentToo(_ state: Words) async throws {
        let (screen, view) = try await open()

        defer { screen.close() }

        put(state, into: view)

        var sent: String?

        field.settle { text in
            sent = text

            return ""
        }

        let words = sent

        #expect(words == Self.dictated)
    }

    @Test func fieldThatIsLockedKeepsItsTextAndTheKeyboard() async throws {
        let (screen, view) = try await open()

        defer { screen.close() }

        let id = UUID()
        let file = MessageAttachment(id: id, file: URL(filePath: "/a.png"), name: "a.png")

        view.insertText("look")
        drafts[terminal.id].attach(DraftAttachment(id: id, state: .ready(file)))
        drafts[terminal.id].begin()

        #expect(await eventually { view.textColor == .secondaryLabel })

        view.insertText(" here")
        view.setMarkedText(" and there", selectedRange: NSRange(location: 10, length: 0))
        view.deleteBackward()

        #expect(view.text == "look")
        #expect(view.isFirstResponder)

        drafts[terminal.id].sent()

        #expect(await eventually { view.text.isEmpty })

        view.insertText("next")

        #expect(drafts[terminal.id].text == "next")
    }

    @Test func fieldGrowsToFiveLines() async throws {
        let (screen, view) = try await open()

        defer { screen.close() }

        let line = view.bounds.height

        view.insertText("1\n2\n3\n4\n5")

        #expect(await eventually { abs(view.bounds.height - 5 * line) < 5 })

        let five = view.bounds.height

        view.insertText("\n6\n7")
        try await Task.sleep(for: .milliseconds(500))

        #expect(view.bounds.height == five)
    }

    /// A shell reads quotes only as they are typed.
    @Test func proseIsCorrectedAndACommandIsNot() {
        let view = MessageTextView()

        view.write(prose: true)

        #expect(view.autocorrectionType == .yes)
        #expect(view.autocapitalizationType == .sentences)

        view.write(prose: false)

        #expect(view.autocorrectionType == .no)
        #expect(view.autocapitalizationType == .none)
        #expect(view.smartQuotesType == .no)
        #expect(view.smartDashesType == .no)
    }
}
