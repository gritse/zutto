//
//  WindowSizerViewTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import Hangar
@testable import HangarRelayTestSupport

/// The view that gives its window the size of a grid of cells, in a real window. The
/// windows here are never put on screen.
@MainActor
struct WindowSizerViewTests {
    /// A window that says it is full screen, which a window off screen cannot be.
    private final class FullScreenWindow: NSWindow {
        override var styleMask: NSWindow.StyleMask {
            get { super.styleMask.union(.fullScreen) }
            set { super.styleMask = newValue }
        }
    }

    private static let visible = (NSScreen.main?.visibleFrame ?? .zero)

    /// Near the visible frame's top-left corner, so that the grid fits below it.
    private static let start = CGRect(x: visible.minX + 20, y: visible.maxY - 220, width: 300, height: 200)

    private static let config = Config()
    private static let grid = WindowGrid(columns: 100, rows: 30)

    private let sizer = WindowSizerView()

    private static func window(fullScreen: Bool = false) -> NSWindow {
        let style: NSWindow.StyleMask = [.titled, .resizable]
        let window = fullScreen
            ? FullScreenWindow(contentRect: .zero, styleMask: style, backing: .buffered, defer: true)
            : NSWindow(contentRect: .zero, styleMask: style, backing: .buffered, defer: true)

        window.setFrame(start, display: false)

        return window
    }

    private func request(counting sized: Counter) -> WindowSizerView.Request? {
        Self.grid.map {
            WindowSizerView.Request(grid: $0, config: Self.config, isSidebarHidden: true, showsTabStrip: true) {
                sized.count += 1
            }
        }
    }

    private final class Counter {
        var count = 0
    }

    @Test func windowTakesTheGridWithTheTabStripAboveAndKeepsItsTopLeftCorner() async {
        let window = Self.window()
        let sized = Counter()

        window.contentView?.addSubview(sizer)
        sizer.request(request(counting: sized))

        await waitUntil { sized.count > 0 }

        let cell = Self.config.cellSize(backingScale: window.backingScaleFactor)
        let content = window.contentRect(forFrameRect: window.frame).size

        #expect(sized.count == 1)
        #expect(content.width == (100 * cell.width + 2 * Self.config.paddingX).rounded(.up))
        #expect(content.height == (30 * cell.height + 2 * Self.config.paddingY + TabStrip.height).rounded(.up))
        #expect(window.frame.minX == Self.start.minX)
        #expect(window.frame.maxY == Self.start.maxY)
    }

    @Test func requestTakenBackBeforeItsTurnSizesNothing() async throws {
        let window = Self.window()
        let sized = Counter()

        window.contentView?.addSubview(sizer)
        sizer.request(request(counting: sized))
        sizer.request(nil)

        // Nothing is on its way to wait for: the run loop's next turns go by.
        try await Task.sleep(for: .milliseconds(200))

        #expect(sized.count == 0)
        #expect(window.frame == Self.start)
    }

    @Test func fullScreenWindowKeepsItsSizeAndIsToldItIsSized() async {
        let window = Self.window(fullScreen: true)
        let sized = Counter()

        window.contentView?.addSubview(sizer)
        sizer.request(request(counting: sized))

        await waitUntil { sized.count > 0 }

        #expect(sized.count == 1)
        #expect(window.frame == Self.start)
    }
}
