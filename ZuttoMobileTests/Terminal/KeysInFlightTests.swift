//
//  KeysInFlightTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
@testable import ZuttoTerminal

/// A key that is pressed while the screen is on its way to another tab: the finger has lifted, the bar says the other
/// tab's name, and the terminal of the one that is left still has the keyboard. Such a key ran in the old tab's shell.
@MainActor
@Suite(.timeLimit(.minutes(2)), .serialized)
struct KeysInFlightTests {
    private let store = ZuttoStore.preview()
    private let drafts: MessageDrafts
    private let tabs: [WorkspaceTab.ID]
    private let pager: TabPager

    init() throws {
        drafts = MessageDrafts(store.messages)
        tabs = try #require(store.machines[0].workspaces?.first { $0.name == "Storefront" }?.tabs.map(\.id))

        // SwiftUI says no end: the way takes the half second that is waited for one at most.
        pager = TabPager(tabs[0], animate: EndingAnimation { _, change, _ in change() })
    }

    private func open() throws -> HostedScreen {
        try HostedScreen(NavigationStack {
            TerminalScreen(id: tabs[0], pictures: TerminalPictures(), drafts: drafts, pager: pager)
        }.environment(store))
    }

    /// The person taps the terminal, once it is there and painted.
    private func terminalWithTheKeyboard(on screen: HostedScreen) async throws -> PhoneTerminalView {
        let terminal = store.terminal(for: tabs[0])

        #expect(await eventually { terminal.takesInput && screen.view(PhoneTerminalView.self)?.window != nil })
        terminal.isFocused = true
        #expect(await eventually { screen.view(PhoneTerminalView.self)?.isFirstResponder == true })

        return try #require(screen.view(PhoneTerminalView.self))
    }

    private func swipe(to distance: CGFloat) {
        pager.move(to: distance, among: tabs, canMakeTabs: false)
        pager.lift(distance: distance, speed: 0, makeTab: { nil }, leaving: {})
    }

    @Test func aKeyInTheFlightIsRefused() async throws {
        let screen = try open()

        defer { screen.close() }

        let (old, new) = (store.terminal(for: tabs[0]), store.terminal(for: tabs[1]))
        let view = try await terminalWithTheKeyboard(on: screen)

        view.insertText("a")
        #expect(old.refusedInputs == 0)

        swipe(to: -300)

        // In the same turn already.
        #expect(pager.isTurning)
        view.insertText("x")
        #expect(old.refusedInputs == 1)
        #expect(!old.press(.enter))
        #expect(old.refusedInputs == 2)

        // The keyboard is still there, and no key of the row is grey.
        #expect(view.isFirstResponder)
        #expect(old.takesInput)

        #expect(await eventually { !pager.isTurning && screen.view(PhoneTerminalView.self)?.isFirstResponder == true && new.takesInput })
        #expect(screen.view(PhoneTerminalView.self) !== view)

        screen.view(PhoneTerminalView.self)?.insertText("b")
        #expect(new.refusedInputs == 0)
    }

    /// "New Tab" in the menu, tapped during the flight, shows a third tab: the first one takes keys again all the same.
    @Test func theTabThatWasLeftTakesKeysAgainWhateverCameInBetween() async throws {
        var told: [(tab: WorkspaceTab.ID, isOnTheWay: Bool)] = []

        pager.width = 400
        pager.onTurn = { told.append(($0, $1)) }

        swipe(to: -300)
        pager.tabs.show(tabs[2])

        #expect(await eventually { told.count == 2 })
        #expect(told.map(\.tab) == [tabs[0], tabs[0]])
        #expect(told.map(\.isOnTheWay) == [true, false])
    }

    /// The row's `ctrl` is for the next key, which is the other tab's: held here, it made ^C of the next "c".
    @Test func noModifierOfTheRowIsHeldInTheFlight() async throws {
        let screen = try open()

        defer { screen.close() }

        let terminal = store.terminal(for: tabs[0])

        _ = try await terminalWithTheKeyboard(on: screen)
        swipe(to: -300)

        #expect(!RowKey.control.press(in: terminal))
        #expect(!terminal.holdsControl)
        #expect(terminal.refusedInputs == 1)
    }

    /// A swipe that was too short: nobody has turned to another tab.
    @Test func aKeyOnTheWayBackCounts() async throws {
        let screen = try open()

        defer { screen.close() }

        let terminal = store.terminal(for: tabs[0])
        let view = try await terminalWithTheKeyboard(on: screen)

        swipe(to: -20)

        #expect(pager.isMoving && !pager.isTurning)
        view.insertText("a")
        #expect(terminal.refusedInputs == 0)
    }

    /// The field of the tab that is left takes no letters either, and a word that was only proposed stays as it stands.
    @Test func aLetterInTheFlightIsInNoMessage() async throws {
        drafts.write("run ", in: tabs[0])
        drafts.open(tabs[0])

        let screen = try open()

        defer { screen.close() }

        #expect(await eventually { screen.view(MessageTextView.self)?.isFirstResponder == true })

        let view = try #require(screen.view(MessageTextView.self))

        view.setMarkedText("the tests", selectedRange: NSRange(location: 9, length: 0))
        #expect(drafts[tabs[0]].text == "run the tests")

        swipe(to: -300)
        #expect(await eventually(within: .milliseconds(400)) { view.markedTextRange == nil })
        #expect(pager.isTurning)

        view.insertText("x")
        #expect(view.text == "run the tests")
        #expect(view.delegate?.textView?(view, shouldChangeTextInRanges: [NSValue(range: NSRange(location: 0, length: 0))], replacementText: "x") == false)

        #expect(await eventually { !pager.isTurning })
        #expect(drafts[tabs[0]].text == "run the tests")
        #expect(drafts[tabs[1]].text.isEmpty)
    }
}
