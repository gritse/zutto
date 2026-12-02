//
//  RelayedTerminalViewTests.swift
//  HangarTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Hangar

@MainActor
struct RelayedTerminalViewTests {
    private static let config = Config(values: [
        "background": ["#102030"],
        "foreground": ["#a0b0c0"],
        "palette": ["1=#cc0000"],
    ])

    private func view() -> RelayedTerminalView {
        RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    }

    @Test func viewWithoutAConfigKnowsNoFacts() {
        #expect(view().windowFacts == nil)
    }

    @Test func factsAreTheColorsOfTheConfigAndTheSizeOfACell() throws {
        let view = view()

        view.config = Self.config

        let facts = try #require(view.windowFacts)

        #expect(facts.foreground == Color(red8: 0xA0, green8: 0xB0, blue8: 0xC0))
        #expect(facts.background == Color(red8: 0x10, green8: 0x20, blue8: 0x30))
        #expect(facts.palette.count == 16)
        #expect(facts.palette[1] == Color(red8: 0xCC, green8: 0, blue8: 0))
        #expect(facts.cellWidth > 0)
        #expect(facts.cellHeight > 0)
    }

    /// The headless terminal is told the facts so that it answers as the view's own
    /// terminal would. Here both are asked the same, and have to say the same.
    @Test(arguments: [
        "\u{1B}]10;?\u{07}",
        "\u{1B}]11;?\u{07}",
        "\u{1B}]12;?\u{07}",
        "\u{1B}]4;1;?\u{07}",
        "\u{1B}]4;200;?\u{07}",
        "\u{1B}[14t",
        "\u{1B}[16t",
        "\u{1B}[18t",
        "\u{1B}[c",
        "\u{1B}[?u",
    ])
    func headlessTerminalAnswersAsTheViewDoes(question: String) async throws {
        let view = view()
        var viewAnswered: [UInt8] = []

        view.onInput = { viewAnswered += $0 }
        view.config = Self.config

        let size = view.terminalDimensions
        let screen = RelayScreen(cols: size.cols, rows: size.rows)

        screen.apply(try #require(view.windowFacts))

        let (_, answers) = screen.read(Array(question.utf8)[...])

        view.feed(byteArray: Array(question.utf8)[...])

        await waitUntil { !viewAnswered.isEmpty }

        #expect(!answers.isEmpty)
        #expect(String(decoding: answers, as: UTF8.self) == String(decoding: viewAnswered, as: UTF8.self))
    }

    @Test func restylingIsReported() {
        let view = view()
        var restyles = 0

        view.onRestyle = { restyles += 1 }
        view.config = Self.config
        view.config = Self.config
        view.config = Config(values: ["background": ["#ffffff"]])

        #expect(restyles == 2)
    }

    @Test func titleAndInputAreHandedOn() async {
        let view = view()
        var titles: [String] = []

        view.onTitle = { titles.append($0) }
        view.feed(byteArray: Array("\u{1B}]2;hello\u{07}".utf8)[...])

        await waitUntil { !titles.isEmpty }

        #expect(titles == ["hello"])
    }
}
