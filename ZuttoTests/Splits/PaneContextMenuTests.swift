//
//  PaneContextMenuTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import SwiftUI
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The items a pane's context menu has as it opens, in a real window: SwiftUI makes the
/// menu, and puts a change in a moment after it opened unless it is told before.
@MainActor
@Suite(.serialized)
struct PaneContextMenuTests {
    private static let always = [
        "Split Right", "Split Down", "Split Left", "Split Up", "",
        "Move Pane Left", "Move Pane Right", "Move Pane Up", "Move Pane Down", "Move Pane to New Tab", "",
        "Close Tab",
    ]

    private let terminal = RelayedTerminalView(frame: .zero)
    private let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 600, height: 400), styleMask: .borderless, backing: .buffered, defer: false)

    init() {
        let pane = ShownPane(id: tabID(1, 1), frame: .zero, content: .terminal, isDimmed: false, search: nil, imagePasteNote: nil)

        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: PaneView(
            pane: pane,
            terminal: terminal,
            config: Config(),
            searchText: .constant(""),
            send: { _ in },
            searchSend: { _ in }
        ))
        window.orderFront(nil)
        window.contentView?.layoutSubtreeIfNeeded()
        terminal.feed(text: FourCorners.printed)
    }

    /// Knows a picture without keeping it.
    private final class SeenPicture {
        weak var image: CGImage?
    }

    /// Right-clicks and returns the items the menu had at the moment it opened. The menu is
    /// closed again at once.
    private func itemsOfTheMenu(onPicture: Bool, opened: @escaping @MainActor () -> Void = {}) throws -> [String] {
        var items: [String] = []

        let opening = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            MainActor.assumeIsolated {
                guard let menu = note.object as? NSMenu else {
                    return
                }

                items = menu.items.map(\.title)
                opened()

                // Tracking takes a call to end it only once it runs.
                let closing = Timer(timeInterval: 0.05, repeats: true) { timer in
                    timer.invalidate()
                    MainActor.assumeIsolated { menu.cancelTrackingWithoutAnimation() }
                }

                RunLoop.main.add(closing, forMode: .eventTracking)
            }
        }

        defer { NotificationCenter.default.removeObserver(opening) }

        let inTerminal = onPicture ? CGPoint(x: 12, y: terminal.bounds.height - 12) : CGPoint(x: terminal.bounds.width - 20, y: 20)
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: terminal.convert(inTerminal, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))

        window.sendEvent(event)

        return items
    }

    @Test func menuHasCopyImageOnAPictureAloneFromTheMomentItOpens() throws {
        defer { window.close() }

        #expect(try itemsOfTheMenu(onPicture: false) == Self.always)
        #expect(try itemsOfTheMenu(onPicture: true) == ["Copy Image", ""] + Self.always)
        #expect(try itemsOfTheMenu(onPicture: false) == Self.always)
        #expect(try itemsOfTheMenu(onPicture: true) == ["Copy Image", ""] + Self.always)
        #expect(terminal.clickedPicture.image == nil)
    }

    /// Neither the terminal nor what SwiftUI keeps of the menu has the pixels any longer.
    @Test func pictureIsLetGoOfOnceTheMenuIsClosed() async throws {
        defer { window.close() }

        let seen = SeenPicture()
        var wasSeen = false

        _ = try itemsOfTheMenu(onPicture: true) {
            seen.image = terminal.clickedPicture.image
            wasSeen = seen.image != nil
        }

        #expect(wasSeen)

        await waitUntil { seen.image == nil }

        #expect(seen.image == nil)
    }
}
