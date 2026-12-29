//
//  ClickedPictureTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// Which clicks open a pane's context menu, in both views, and with which picture. The
/// menu itself is `PaneContextMenuTests`'.
@MainActor
struct ClickedPictureTests {
    enum Kind: CaseIterable {
        case relayed
        case direct
    }

    /// The view a click that the terminal does not take comes to, in place of SwiftUI's,
    /// which opens the menu then.
    private final class MenuHost: NSView {
        var opened: [CGImage?] = []

        private var terminal: (any TabTerminal)? {
            subviews.first as? any TabTerminal
        }

        override func rightMouseDown(with event: NSEvent) {
            opened.append(terminal?.clickedPicture.image)
        }
    }

    private let host = MenuHost(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

    private func terminal(_ kind: Kind) -> any TabTerminal {
        let frame = host.bounds
        let view: any TabTerminal = kind == .relayed ? RelayedTerminalView(frame: frame) : ZuttoTerminalView(frame: frame)

        host.addSubview(view)

        return view
    }

    /// A right-click on the picture at the top left, or far from it. The host is in no window,
    /// so that its points are the click's.
    private func click(_ view: any TabTerminal, _ flags: NSEvent.ModifierFlags = [], onPicture: Bool = true) throws {
        let location = onPicture ? CGPoint(x: 12, y: 588) : CGPoint(x: 700, y: 20)
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: location, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))

        view.rightMouseDown(with: event)
    }

    private static let readsMouse = "\u{1B}[?1002h\u{1B}[?1006h"

    // MARK: The picture

    @Test(arguments: Kind.allCases)
    func menuOpensWithThePictureUnderThePointerAndLetsItGo(kind: Kind) throws {
        let view = terminal(kind)

        view.feed(text: FourCorners.printed)
        try click(view)

        let image = try #require(host.opened.first ?? nil)

        #expect(host.opened.count == 1)
        #expect(image.width == FourCorners.width)
        #expect(image.height == FourCorners.height)
        #expect(view.clickedPicture.image == nil)
    }

    @Test(arguments: Kind.allCases)
    func menuOpensWithoutAPictureWhereThereIsNone(kind: Kind) throws {
        let view = terminal(kind)

        view.feed(text: FourCorners.printed)
        try click(view, onPicture: false)

        #expect(host.opened == [nil])
    }

    /// The picture is the one that was clicked, also once the program took it away.
    @Test func pictureStaysTheSameWhileTheMenuIsOpen() throws {
        let view = terminal(.relayed)

        view.feed(text: FourCorners.printed)

        let image = view.kittyImage(at: CGPoint(x: 12, y: 588))

        view.clickedPicture.hold(image) {
            view.feed(text: "\u{1B}_Ga=d,d=A\u{1B}\\\u{1B}[2J")

            #expect(view.kittyImage(at: CGPoint(x: 12, y: 588)) == nil)
            #expect(view.clickedPicture.image == image)
        }

        #expect(view.clickedPicture.image == nil)
    }

    // MARK: Whose the click is

    @Test(arguments: Kind.allCases)
    func shiftOpensTheMenuWhileAProgramReadsTheMouse(kind: Kind) throws {
        let view = terminal(kind)

        view.feed(text: Self.readsMouse + FourCorners.printed)
        try click(view, .shift)

        #expect(host.opened.count == 1)
        #expect(host.opened.first != .some(nil))
    }

    @Test func clickWithoutShiftIsTheProgramsThatReadsTheMouse() async throws {
        let view = RelayedTerminalView(frame: host.bounds)
        var sent = ""

        host.addSubview(view)
        view.onInput = { sent += String(decoding: $0, as: UTF8.self) }
        view.feed(text: Self.readsMouse + FourCorners.printed)
        try click(view)
        await waitUntil { !sent.isEmpty }

        #expect(host.opened.isEmpty)
        // An event that a test makes has no number of its button: only that it is told.
        #expect(sent.hasPrefix("\u{1B}[<"))
    }

    /// A program can ask for the clicks with Shift, too (XTSHIFTESCAPE).
    @Test func clickWithShiftIsTheProgramsThatAsksForThat() throws {
        let view = terminal(.relayed)

        view.feed(text: Self.readsMouse + "\u{1B}[>1s" + FourCorners.printed)
        try click(view, .shift)

        #expect(host.opened.isEmpty)
    }
}
