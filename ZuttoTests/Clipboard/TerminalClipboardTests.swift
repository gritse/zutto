//
//  TerminalClipboardTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// Both terminal views report what a program asks of the clipboard through OSC 52, and
/// do nothing about it themselves: a read gets no answer from the view, and a write
/// leaves the pasteboard alone.
@MainActor
struct TerminalClipboardTests {
    private static let read = "\u{1B}]52;c;?\u{07}"
    private static let write = "\u{1B}]52;c;aGVsbG8=\u{07}"

    /// A view of each kind, with what it reported.
    private static func views() -> [(view: any TabTerminal, asked: Asked)] {
        let relayed = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let direct = ZuttoTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        let views: [any TabTerminal] = [relayed, direct]

        return views.map { view in
            let asked = Asked()

            view.clipboardAsked = { asked.asks.append($0) }

            return (view, asked)
        }
    }

    private final class Asked {
        var asks: [ClipboardAsk] = []
    }

    @Test func readIsReportedAndTheViewAnswersNothing() async {
        for (view, asked) in Self.views() {
            var sent: [UInt8] = []

            (view as? RelayedTerminalView)?.onInput = { sent += $0 }
            view.feed(text: Self.read)

            await waitUntil { !asked.asks.isEmpty }

            #expect(asked.asks == [.read], "\(type(of: view))")
            #expect(sent.isEmpty, "\(type(of: view))")
        }
    }

    @Test func writeIsReportedAndThePasteboardIsLeftAlone() async {
        let before = NSPasteboard.general.changeCount

        for (view, asked) in Self.views() {
            view.feed(text: Self.write)

            await waitUntil { !asked.asks.isEmpty }

            #expect(asked.asks == [.write("hello")], "\(type(of: view))")
        }

        #expect(NSPasteboard.general.changeCount == before)
    }
}
