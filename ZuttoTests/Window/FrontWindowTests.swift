//
//  FrontWindowTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// Which of the app's windows is in front, and closing one that is not ours. The windows
/// here are never put on screen.
@MainActor
struct FrontWindowTests {
    // MARK: The state

    @Test func windowThatTakesTheKeyboardIsInFront() {
        var state = WorkspacesState()

        expect(.otherWindowInFront(true), on: &state) { $0.frontWindow = .other }
        expect(.settings(.windowKeyChanged(isKey: true)), on: &state, effects: [.settings(.listChoices)]) { $0.frontWindow = .settings }
        expect(.otherWindowInFront(true), on: &state) { $0.frontWindow = .other }
        expect(.windowKeyChanged(isKey: true), on: &state) { $0.frontWindow = .own }
    }

    /// A sheet, an alert or the panel of colours took it.
    @Test(arguments: [FrontWindow.own, .settings, .other])
    func windowThatLosesTheKeyboardStaysInFront(front: FrontWindow) {
        var state = WorkspacesState()

        state.frontWindow = front

        expect(.windowKeyChanged(isKey: false), on: &state) { $0.isWindowKey = false }
        expect(.settings(.windowKeyChanged(isKey: false)), on: &state)
    }

    /// Zutto's own may be in the Dock, and take no keyboard then.
    @Test func windowThatClosesIsNotInFrontAnyMore() {
        var state = WorkspacesState()

        state.frontWindow = .other
        expect(.otherWindowInFront(false), on: &state) { $0.frontWindow = .own }

        state.frontWindow = .settings
        expect(.settings(.windowClosed), on: &state, effects: [.settings(.closeColorPanel)]) { $0.frontWindow = .own }
    }

    @Test func windowInTheDockIsNotInFront() {
        var state = WorkspacesState()

        expect(.windowMinimized(true), on: &state) {
            $0.isWindowMinimized = true
            $0.frontWindow = nil
        }

        // Another one comes and goes meanwhile.
        expect(.otherWindowInFront(true), on: &state) { $0.frontWindow = .other }
        expect(.otherWindowInFront(false), on: &state) { $0.frontWindow = nil }
        expect(.settings(.windowKeyChanged(isKey: true)), on: &state, effects: [.settings(.listChoices)]) { $0.frontWindow = .settings }
        expect(.settings(.windowClosed), on: &state, effects: [.settings(.closeColorPanel)]) { $0.frontWindow = nil }

        expect(.windowMinimized(false), on: &state) {
            $0.isWindowMinimized = false
            $0.frontWindow = .own
        }
    }

    @Test func windowThatGoesToTheDockBehindAnotherLeavesThatInFront() {
        var state = WorkspacesState()

        state.frontWindow = .settings

        expect(.windowMinimized(true), on: &state) { $0.isWindowMinimized = true }
        expect(.windowMinimized(false), on: &state) { $0.isWindowMinimized = false }
    }

    /// The one behind closed.
    @Test func windowThatClosesBehindAnotherLeavesThatInFront() {
        var state = WorkspacesState()

        state.frontWindow = .settings
        expect(.otherWindowInFront(false), on: &state)

        state.frontWindow = .other
        expect(.settings(.windowClosed), on: &state, effects: [.settings(.closeColorPanel)])
    }

    @Test func otherWindowIsClosedOnlyWhileItIsInFront() {
        var state = WorkspacesState()

        expect(.otherWindowCloseRequested, on: &state)

        state.frontWindow = .other

        expect(.otherWindowCloseRequested, on: &state, effects: [.closing(.closeOtherWindow)])
    }

    // MARK: The windows

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled, .closable], backing: .buffered, defer: true)

        window.isReleasedWhenClosed = false

        return window
    }

    @Test func windowOfOursAndWhatBelongsToAWindowIsNoOther() {
        let about = makeWindow()
        let ours = makeWindow()
        let popover = makeWindow()

        #expect(about.isAnotherOne)

        let holder = NSView()

        holder.addSubview(WindowKeyWatchView())
        ours.contentView?.addSubview(holder)
        #expect(!ours.isAnotherOne)

        about.addChildWindow(popover, ordered: .above)
        #expect(!popover.isAnotherOne)
        about.removeChildWindow(popover)
    }

    /// macOS brings back a window that was in the Dock there, and says nothing of it then.
    @Test(arguments: [false, true])
    func windowSaysWhetherItIsInTheDockAsSoonAsItIsThere(isInTheDock: Bool) {
        final class Window: NSWindow {
            var isInTheDock = false
            override var isMiniaturized: Bool { isInTheDock }
        }

        let window = Window(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: .titled, backing: .buffered, defer: true)
        let watch = WindowKeyWatchView()
        var state = WorkspacesState()

        window.isReleasedWhenClosed = false
        window.isInTheDock = isInTheDock
        watch.keyChanged = { workspacesReduce(state: &state, action: .windowKeyChanged(isKey: $0)) }
        watch.minimized = { workspacesReduce(state: &state, action: .windowMinimized($0)) }
        window.contentView?.addSubview(watch)

        #expect(state.isWindowMinimized == isInTheDock)
        #expect(state.frontWindow == (isInTheDock ? nil : .own))
        #expect(AppCommand.closeTab.isEnabled(in: state) == !isInTheDock)
    }

    /// Whether anything of the window can be seen, as soon as it is there and as it changes.
    @Test func windowSaysWhetherItIsCovered() {
        final class Window: NSWindow {
            var isSeen = false
            override var occlusionState: OcclusionState { isSeen ? .visible : [] }
        }

        let window = Window(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: .titled, backing: .buffered, defer: true)
        let watch = WindowKeyWatchView()
        var covered: [Bool] = []

        window.isReleasedWhenClosed = false
        watch.covered = { covered.append($0) }
        window.contentView?.addSubview(watch)
        #expect(covered == [true])

        for isSeen in [true, false] {
            window.isSeen = isSeen
            NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }

        #expect(covered == [true, false, true])
    }

    @Test func watchTellsOfTheOtherWindowsAlone() {
        let about = makeWindow()
        let update = makeWindow()
        let ours = makeWindow()
        var told: [Bool] = []

        ours.contentView?.addSubview(WindowKeyWatchView())

        let watch = OtherWindowWatch { told.append($0) }
        let center = NotificationCenter.default

        center.post(name: NSWindow.didBecomeKeyNotification, object: ours)
        center.post(name: NSWindow.willCloseNotification, object: about)
        #expect(told.isEmpty)

        center.post(name: NSWindow.didBecomeKeyNotification, object: about)
        center.post(name: NSWindow.didBecomeKeyNotification, object: update)
        center.post(name: NSWindow.willCloseNotification, object: about)
        #expect(told == [true, true])

        center.post(name: NSWindow.willCloseNotification, object: update)
        #expect(told == [true, true, false])

        withExtendedLifetime(watch) {}
    }
}
