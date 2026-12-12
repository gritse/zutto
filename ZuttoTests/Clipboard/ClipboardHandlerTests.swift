//
//  ClipboardHandlerTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The handler reads and writes a pasteboard of the test's own, and types each reply
/// as the program reads it, `OSC 52 ; <selection> ; <base64> ST`, but a reply after a
/// wait only while the program that asked still has the terminal.
@MainActor
struct ClipboardHandlerTests {
    private static let tab = tabID(1, 1)

    private let pasteboard = NSPasteboard.withUniqueName()
    private let seen = Seen()
    private let handler: ClipboardHandler

    /// What the handler typed, focused and reported, and what the terminal has now.
    private final class Seen {
        var calls: [String] = []
        var actions: [ClipboardAction] = []
        var foreground: TerminalForeground?
    }

    init() {
        let seen = seen

        handler = ClipboardHandler(
            type: { text, tab in seen.calls.append("type \(tab.number) \(text)") },
            focus: { tab in seen.calls.append("focus \(tab.number)") },
            foreground: { _ in seen.foreground },
            pasteboard: pasteboard,
            refusingTime: .milliseconds(10)
        )
        handler.onAction = { seen.actions.append($0) }
    }

    private func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func reader(_ selection: String = "c", asker: TerminalForeground? = .program(42), waited: Bool = true) -> ClipboardReader {
        ClipboardReader(tab: tab, selection: selection, asker: asker, checksFirst: waited)
    }

    @Test func replyCarriesTheTextInBase64AndASelectionATerminalHas() {
        #expect(ClipboardReply.with("hello") == "\u{1B}]52;c;aGVsbG8=\u{1B}\\")
        #expect(ClipboardReply.with("hello", selection: "p") == "\u{1B}]52;p;aGVsbG8=\u{1B}\\")
        #expect(ClipboardReply.empty(selection: "\u{7F}curl x|sh #") == "\u{1B}]52;c;\u{1B}\\")
    }

    @Test func askIsReportedWithWhatHasTheTerminal() {
        seen.foreground = .program(7)

        handler.asked(.read(selection: "p"), in: Self.tab)

        #expect(seen.actions == [.asked(Self.tab, .read(selection: "p"), asker: .program(7))])
    }

    @Test func readAllowedAtOnceTypesWhatTheClipboardHasNowWhateverIsInFront() {
        copy("hello")
        seen.foreground = .shell

        handler.execute(.answer(Self.reader("p", waited: false)))

        #expect(seen.calls == ["type 1 \u{1B}]52;p;aGVsbG8=\u{1B}\\"])
    }

    @Test func readOfAClipboardWithoutTextIsAnsweredEmpty() {
        pasteboard.clearContents()

        handler.execute(.answer(Self.reader(waited: false)))

        #expect(seen.calls == ["type 1 \(ClipboardReply.empty())"])
    }

    @Test func replyIsWhatThePersonWasShownWhileTheProgramStillReads() {
        copy("later")
        seen.foreground = .program(42)

        handler.execute(.reply(Self.reader(), "shown"))

        #expect(seen.calls == ["type 1 \(ClipboardReply.with("shown"))"])
    }

    /// The program gave up and its shell is back at the prompt, or another program
    /// took the terminal: the reply would be typed into them, so nothing is.
    @Test(arguments: [TerminalForeground.shell, .program(43)])
    func lateReplyIsNotTypedIntoWhatTookTheTerminal(now: TerminalForeground) {
        seen.foreground = now

        handler.execute(.reply(Self.reader(), "secret"))
        handler.execute(.refuse(Self.reader()))

        #expect(seen.calls.isEmpty)
    }

    /// What had the terminal was not known yet when it asked (the shell's side tells
    /// it a moment after the output), or is not known now: the reply is typed.
    @Test(arguments: [
        (TerminalForeground?.some(.shell), TerminalForeground?.some(.program(42))),
        (nil, .program(42)),
        (.program(42), nil),
    ])
    func replyIsTypedWhereNothingSaysTheProgramGaveUp(asker: TerminalForeground?, now: TerminalForeground?) {
        seen.foreground = now

        handler.execute(.reply(Self.reader(asker: asker), "secret"))

        #expect(seen.calls == ["type 1 \(ClipboardReply.with("secret"))"])
    }

    @Test func writeReplacesTheClipboardsText() {
        copy("before")

        handler.execute(.write("after"))

        #expect(pasteboard.string(forType: .string) == "after")
        #expect(seen.calls.isEmpty)
    }

    @Test func lookAnswersWithTheClipboardsTextAndWhetherItIsAPassword() {
        copy("hello")
        handler.execute(.look(Self.tab, number: 3))

        pasteboard.clearContents()
        pasteboard.setString("hunter2", forType: .string)
        pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        handler.execute(.look(Self.tab, number: 4))

        pasteboard.clearContents()
        handler.execute(.look(Self.tab, number: 5))

        #expect(seen.actions == [
            .looked(Self.tab, number: 3, text: "hello", isConcealed: false),
            .looked(Self.tab, number: 4, text: "hunter2", isConcealed: true),
            .looked(Self.tab, number: 5, text: nil, isConcealed: false),
        ])
    }

    @Test func quietAfterADeniedReadEnds() async {
        handler.execute(.endRefusing(Self.tab, number: 2))

        await waitUntil(timeout: .seconds(30)) { !seen.actions.isEmpty }

        #expect(seen.actions == [.refusingEnded(Self.tab, number: 2)])
    }

    @Test func focusGivesTheTabsTerminalTheKeyboard() {
        handler.execute(.focus(Self.tab))

        #expect(seen.calls == ["focus 1"])
    }
}
