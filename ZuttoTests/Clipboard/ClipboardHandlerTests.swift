//
//  ClipboardHandlerTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// The handler reads and writes a pasteboard of the test's own, and types each reply
/// as the program reads it: `OSC 52 ; c ; <base64> ST`.
@MainActor
struct ClipboardHandlerTests {
    private static let tab = tabID(1, 1)

    private let pasteboard = NSPasteboard.withUniqueName()
    private let typed = Typed()
    private let handler: ClipboardHandler

    /// What the handler typed and focused, in order.
    private final class Typed {
        var calls: [String] = []
    }

    init() {
        let typed = typed

        handler = ClipboardHandler(
            type: { text, tab in typed.calls.append("type \(tab.number) \(text)") },
            focus: { tab in typed.calls.append("focus \(tab.number)") },
            pasteboard: pasteboard
        )
    }

    private func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    @Test func replyCarriesTheTextInBase64() {
        #expect(ClipboardReply.with("hello") == "\u{1B}]52;c;aGVsbG8=\u{1B}\\")
        #expect(ClipboardReply.empty == "\u{1B}]52;c;\u{1B}\\")
    }

    @Test func readAllowedAtOnceTypesWhatTheClipboardHasNow() {
        copy("hello")

        handler.execute(.answer(Self.tab))

        #expect(typed.calls == ["type 1 \u{1B}]52;c;aGVsbG8=\u{1B}\\"])
    }

    @Test func readOfAClipboardWithoutTextIsAnsweredEmpty() {
        pasteboard.clearContents()

        handler.execute(.answer(Self.tab))

        #expect(typed.calls == ["type 1 \(ClipboardReply.empty)"])
    }

    @Test func replyIsWhatThePersonWasShownWhateverTheClipboardHasNow() {
        copy("later")

        handler.execute(.reply(Self.tab, "shown"))

        #expect(typed.calls == ["type 1 \(ClipboardReply.with("shown"))"])
    }

    @Test func refusalTypesTheEmptyReply() {
        handler.execute(.refuse(Self.tab))

        #expect(typed.calls == ["type 1 \(ClipboardReply.empty)"])
    }

    @Test func writeReplacesTheClipboardsText() {
        copy("before")

        handler.execute(.write("after"))

        #expect(pasteboard.string(forType: .string) == "after")
        #expect(typed.calls.isEmpty)
    }

    @Test func lookAnswersWithTheClipboardsText() {
        var looked: [ClipboardAction] = []

        handler.onAction = { looked.append($0) }
        copy("hello")
        handler.execute(.look(Self.tab, number: 3))
        pasteboard.clearContents()
        handler.execute(.look(Self.tab, number: 4))

        #expect(looked == [.looked(Self.tab, number: 3, text: "hello"), .looked(Self.tab, number: 4, text: nil)])
    }

    @Test func focusGivesTheTabsTerminalTheKeyboard() {
        handler.execute(.focus(Self.tab))

        #expect(typed.calls == ["focus 1"])
    }
}
