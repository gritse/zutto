//
//  RelayedTerminalViewTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    @Test func viewWithoutAConfigHasNoColorsToTell() {
        #expect(view().windowColors == nil)
    }

    @Test func colorsAreTheOnesOfTheConfig() throws {
        let view = view()

        view.config = Self.config

        let colors = try #require(view.windowColors)

        #expect(colors.foreground == WindowColor(red8: 0xA0, green8: 0xB0, blue8: 0xC0))
        #expect(colors.background == WindowColor(red8: 0x10, green8: 0x20, blue8: 0x30))
        #expect(colors.palette.count == 16)
        #expect(colors.palette[1] == WindowColor(red8: 0xCC, green8: 0, blue8: 0))
    }

    @Test func sizeIsTheOneOfTheViewsTerminalWithTheSizeOfACell() {
        let view = view()
        let size = view.terminalSize

        #expect(size.cols == view.terminalDimensions.cols)
        #expect(size.rows == view.terminalDimensions.rows)
        #expect(size.cellWidth > 0)
        #expect(size.cellHeight > 0)
    }

    /// A font of a size no one reads makes a cell larger than a session takes. The
    /// view then tells a size its session takes, and not one it would end the
    /// connection over, with the tab's shell.
    @Test func sizeOfAViewWithAnAbsurdFontIsOneTheSessionTakes() throws {
        let view = view()

        view.config = Config(values: ["font-size": ["5000"]])

        let size = view.terminalSize

        // The view says how large its cells are to any terminal that asks.
        #expect(view.cellSizeInPixels(source: ViewlessTerminal().terminal)?.height ?? 0 > 4096)
        #expect(size.cellWidth == 0)
        #expect(size.cellHeight == 0)
        #expect(try WindowRequest.resize(size).frames.requests() == [.resize(size)])
    }

    /// The view measures nothing while it is in no window, so it has no new size to tell.
    @Test func viewOutsideAWindowReportsNoResizeWhenItsDisplayChanges() {
        let view = view()
        var resizes = 0

        view.onResize = { resizes += 1 }
        view.viewDidChangeBackingProperties()
        view.viewDidMoveToWindow()

        #expect(resizes == 0)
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

        let screen = RelayScreen()

        screen.resize(to: view.terminalSize)
        screen.restyle(try #require(view.windowColors))

        let (_, answers) = screen.read(Array(question.utf8)[...])

        view.feed(byteArray: Array(question.utf8)[...])

        await waitUntil { !viewAnswered.isEmpty }

        #expect(!answers.isEmpty)
        #expect(String(decoding: answers, as: UTF8.self) == String(decoding: viewAnswered, as: UTF8.self))
    }

    /// SwiftTerm binds its Metal surface to the window a view is in, so the switch
    /// waits for one, as it does in the view that runs its own shell.
    @Test func viewOutsideAWindowDoesNotSwitchToMetal() {
        let view = view()

        view.config = Config(values: ["metal-renderer": ["true"]])
        view.viewDidMoveToWindow()

        #expect(!view.isUsingMetalRenderer)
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

    /// AppKit calls this also when a view lands in a window that looks as the view
    /// did. Styling again would take back the colors a program set, which a view that
    /// was just painted carries.
    @Test func appearanceThatDidNotChangeRestylesNothing() {
        let view = view()
        var restyles = 0

        view.config = Self.config
        view.onRestyle = { restyles += 1 }
        view.viewDidChangeEffectiveAppearance()

        #expect(restyles == 0)
    }

    @Test func otherAppearanceRestylesOnce() {
        let view = view()
        var restyles = 0

        view.appearance = NSAppearance(named: .aqua)
        view.config = Self.config
        view.onRestyle = { restyles += 1 }
        view.appearance = NSAppearance(named: .darkAqua)
        view.viewDidChangeEffectiveAppearance()
        view.viewDidChangeEffectiveAppearance()

        #expect(restyles == 1)
    }

    @Test func whatIsTypedIsHandedOn() async {
        let view = view()
        var input: [UInt8] = []

        view.onInput = { input += $0 }
        view.send(txt: "ls\r")

        await waitUntil { !input.isEmpty }

        #expect(input == Array("ls\r".utf8))
    }
}
