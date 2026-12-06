//
//  WindowCloseGuardTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import HangarKit

/// The guard that asks before a window closes. It stands in front of a delegate that is
/// not Hangar's, and finds out through key-value observing when it was replaced. AppKit
/// documents neither as something to build on, so these tests say when one stops working.
///
/// The windows here are never put on screen.
@MainActor
struct WindowCloseGuardTests {
    /// A delegate like the one SwiftUI gives a window: it takes some of what a window
    /// asks its delegate, and not the rest.
    private final class OtherDelegate: NSObject, NSWindowDelegate {
        var mayClose = true
        private(set) var zoomQuestions = 0

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            mayClose
        }

        func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
            zoomQuestions += 1

            return false
        }
    }

    private let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
    private let other = OtherDelegate()

    @Test func guardDecidesWhetherTheWindowCloses() {
        let closeGuard = WindowCloseGuard()

        closeGuard.install(on: window)
        closeGuard.shouldClose = { false }

        #expect(window.delegate === closeGuard)
        #expect(window.delegate?.windowShouldClose?(window) == false)

        closeGuard.shouldClose = { true }

        #expect(window.delegate?.windowShouldClose?(window) == true)
    }

    @Test func delegateTheWindowHadIsAskedTooOnceTheGuardAllows() {
        let closeGuard = WindowCloseGuard()

        window.delegate = other
        closeGuard.install(on: window)
        other.mayClose = false

        #expect(window.delegate?.windowShouldClose?(window) == false)
    }

    @Test func everythingElseGoesToTheDelegateTheWindowHad() {
        let closeGuard = WindowCloseGuard()

        window.delegate = other
        closeGuard.install(on: window)

        #expect(window.delegate?.windowShouldZoom?(window, toFrame: .zero) == false)
        #expect(other.zoomQuestions == 1)
    }

    @Test func guardTakesOnlyWhatItOrTheDelegateTheWindowHadTakes() {
        let closeGuard = WindowCloseGuard()

        window.delegate = other
        closeGuard.install(on: window)

        #expect(closeGuard.responds(to: #selector(NSWindowDelegate.windowShouldClose(_:))))
        #expect(closeGuard.responds(to: #selector(NSWindowDelegate.windowShouldZoom(_:toFrame:))))
        #expect(!closeGuard.responds(to: #selector(NSWindowDelegate.windowWillResize(_:to:))))
    }

    @Test func viewPutsTheGuardOnTheWindowItIsAddedTo() {
        let view = WindowCloseGuardView()

        view.shouldClose = { false }
        window.delegate = other
        window.contentView?.addSubview(view)

        #expect(window.delegate is WindowCloseGuard)
        #expect(window.delegate?.windowShouldClose?(window) == false)
    }

    @Test func guardTakesItsPlaceBackWhenTheWindowIsGivenAnotherDelegate() {
        let view = WindowCloseGuardView()

        view.shouldClose = { false }
        window.contentView?.addSubview(view)

        // What SwiftUI does when it sets its delegate again.
        window.delegate = other

        #expect(window.delegate is WindowCloseGuard)
        #expect(window.delegate?.windowShouldClose?(window) == false)

        // The delegate that was just set is the one that gets everything else now.
        #expect(window.delegate?.windowShouldZoom?(window, toFrame: .zero) == false)
        #expect(other.zoomQuestions == 1)
    }
}
