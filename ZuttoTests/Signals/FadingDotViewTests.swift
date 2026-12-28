//
//  FadingDotViewTests.swift
//  ZuttoTests
//

import AppKit
import SwiftUI
import Testing
@testable import Zutto

/// The dot that Core Animation fades, in real windows that are never put on screen.
@MainActor
struct FadingDotViewTests {
    private let dot = FadingDotView(rootView: SignalSymbol(signal: .working))

    init() {
        dot.frame = NSRect(x: 0, y: 0, width: 10, height: 10)
    }

    private static func window() -> NSWindow {
        NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: .titled,
            backing: .buffered,
            defer: true
        )
    }

    private var fade: CABasicAnimation? {
        dot.layer?.animation(forKey: FadingDotView.animationKey) as? CABasicAnimation
    }

    @Test func aDotInAWindowFadesOutAndInForGood() throws {
        let window = Self.window()

        window.contentView?.addSubview(dot)

        let fade = try #require(fade)

        #expect(fade.keyPath == "opacity")
        #expect(fade.fromValue as? Double == 1)
        #expect(fade.toValue as? Double == FadingDotView.faded)
        #expect(fade.autoreverses)
        #expect(fade.repeatCount == .infinity)
    }

    /// As a row of the sidebar or a tab that is moved.
    @Test func aDotThatLeftItsWindowFadesInTheNextOne() {
        let first = Self.window()
        let second = Self.window()

        first.contentView?.addSubview(dot)
        dot.removeFromSuperview()
        dot.layer?.removeAllAnimations()
        second.contentView?.addSubview(dot)

        #expect(fade != nil)
    }

    @Test func aClickOnTheDotIsForWhatIsUnderIt() {
        let window = Self.window()

        window.contentView?.addSubview(dot)

        #expect(window.contentView?.hitTest(NSPoint(x: 5, y: 5)) === window.contentView)
    }

    /// A dot whose work ended does not move by a pixel, and one that fades has no rim of
    /// another dot around it.
    @Test func theDotHasThePixelsOfOneThatStandsStill() throws {
        let still = try Self.picture(of: SignalSymbol(signal: .working))
        let fading = try Self.picture(of: SignalSymbol(signal: .working).hidden().overlay { FadingDot(signal: .working) })

        #expect(still.contains { $0 > 0 })
        #expect(fading == still)
    }

    /// How opaque each pixel of the view is.
    private static func picture(of view: some View) throws -> [CGFloat] {
        let window = window()
        let host = NSHostingView(rootView: view.frame(width: 24, height: 24))

        window.contentView = host
        window.setContentSize(NSSize(width: 24, height: 24))
        host.layoutSubtreeIfNeeded()

        let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))

        host.cacheDisplay(in: host.bounds, to: picture)

        return (0..<picture.pixelsHigh).flatMap { y in
            (0..<picture.pixelsWide).map { x in
                picture.colorAt(x: x, y: y)?.alphaComponent ?? 0
            }
        }
    }
}
