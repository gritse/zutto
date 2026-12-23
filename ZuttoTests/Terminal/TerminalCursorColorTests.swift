//
//  TerminalCursorColorTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a tab's terminal answers to `OSC 12 ; ?`, the question for the cursor's color,
/// in the view and in the headless terminal of a tab behind the relay.
@MainActor
struct TerminalCursorColorTests {
    private static let darkConfig = Config(values: ["background": ["#102030"], "foreground": ["#a0b0c0"]])

    private static let cursorConfig = Config(values: [
        "background": ["#102030"],
        "foreground": ["#00ff00"],
        "cursor-color": ["#ff0000"],
    ])

    private static let red = "\u{1B}]12;rgb:ffff/0000/0000\u{1B}\\"
    private static let blue = "\u{1B}]12;rgb:0000/0000/ffff\u{1B}\\"

    private func view(_ config: Config) -> RelayedTerminalView {
        let view = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        view.config = config

        return view
    }

    /// What the view and a headless terminal styled with the view's colors answer.
    private func answers(to question: String, in view: RelayedTerminalView) async throws -> (view: String, headless: String) {
        var viewAnswered: [UInt8] = []

        view.onInput = { viewAnswered += $0 }

        let screen = RelayScreen()

        screen.restyle(try #require(view.windowColors))

        let (_, headless) = screen.read(Array(question.utf8)[...])

        view.feed(byteArray: Array(question.utf8)[...])

        await waitUntil { !viewAnswered.isEmpty }

        return (String(decoding: viewAnswered, as: UTF8.self), String(decoding: headless, as: UTF8.self))
    }

    @Test func cursorColorOfTheConfigIsTheAnswer() async throws {
        let terminal = view(Self.cursorConfig)

        #expect(terminal.windowColors?.cursor == WindowColor(red8: 0xFF, green8: 0, blue8: 0))

        let (view, headless) = try await answers(to: "\u{1B}]12;?\u{07}", in: terminal)

        #expect(view == "\u{1B}]12;rgb:ffff/0000/0000\u{1B}\\")
        #expect(headless == view)
    }

    /// Without one the cursor is drawn in the foreground color, which is the answer.
    @Test func withoutACursorColorTheForegroundIsTheAnswer() async throws {
        let terminal = view(Self.darkConfig)

        #expect(terminal.windowColors?.cursor == nil)

        let (view, headless) = try await answers(to: "\u{1B}]12;?\u{07}", in: terminal)

        #expect(view == "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\")
        #expect(headless == view)
    }

    /// A program's cursor color takes the config's place, also when the view is styled
    /// again, until the program gives it back.
    @Test func cursorColorAProgramGaveBackIsTheConfigsAgain() async throws {
        let terminal = view(Self.cursorConfig)

        terminal.feed(text: "\u{1B}]12;#0000ff\u{07}")
        terminal.config = Self.darkConfig
        terminal.config = Self.cursorConfig

        #expect(try await answers(to: "\u{1B}]12;?\u{07}", in: terminal).view == Self.blue)

        terminal.feed(text: "\u{1B}]112\u{07}")

        #expect(try await answers(to: "\u{1B}]12;?\u{07}", in: terminal).view == Self.red)
    }
}
