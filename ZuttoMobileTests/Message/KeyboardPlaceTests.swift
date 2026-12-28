//
//  KeyboardPlaceTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// When the field for a message goes, and when it gets the keyboard.
@MainActor
struct KeyboardPlaceTests {
    private let drafts = MessageDrafts()
    private let one = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "one")
    private let two = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "two")

    private func terminalHasKeyboard(of tab: WorkspaceTab.ID, afterATap isTapped: Bool) {
        drafts.keyboardMoved(
            from: KeyboardPlace(tab: tab, isInTerminal: false),
            to: KeyboardPlace(tab: tab, isInTerminal: true, taps: isTapped ? 1 : 0)
        )
    }

    @Test func aTapOnTheTerminalClosesTheField() {
        drafts[one].open()
        drafts[one].gotKeyboard()
        drafts[one].write("run")
        terminalHasKeyboard(of: one, afterATap: true)

        #expect(!drafts[one].isOpen)
        #expect(drafts[one].text == "run")
    }

    /// After a sheet, once the app was left, or as the tab is opened again and its terminal is
    /// painted: nobody tapped it, and the person has yet to read what the field says.
    @Test func theFieldStaysWhenTheTerminalHasItsKeyboardBack() {
        let took = drafts[one].takeBack(.message("run the tests"))

        #expect(took)

        terminalHasKeyboard(of: one, afterATap: false)

        #expect(drafts[one].isOpen)

        // The terminal has it already, and is tapped.
        drafts.keyboardMoved(from: KeyboardPlace(tab: one, isInTerminal: true), to: KeyboardPlace(tab: one, isInTerminal: true, taps: 1))

        #expect(!drafts[one].isOpen)
    }

    @Test func aMessageThatWasNotSentStaysInSightToo() {
        drafts[two].write("look")
        drafts[two].wasNotSent("Not sent: the connection was lost.")
        terminalHasKeyboard(of: two, afterATap: false)

        #expect(drafts[two].isOpen)
    }

    @Test func theKeyboardBroughtAlongByASwipeIsForTheOpenField() {
        drafts[two].open()
        drafts[two].gotKeyboard()
        drafts[two].write("run")
        drafts.keyboardMoved(from: KeyboardPlace(tab: one, isInTerminal: true), to: KeyboardPlace(tab: two, isInTerminal: false))

        #expect(drafts[two].wantsKeyboard)

        // The terminal is painted, and has the keyboard first.
        terminalHasKeyboard(of: two, afterATap: false)

        #expect(drafts[two].isOpen)
    }

    @Test func aSwipeOpensNoFieldAndBringsNoKeyboardThatWasNotThere() {
        drafts.keyboardMoved(from: KeyboardPlace(tab: one, isInTerminal: true), to: KeyboardPlace(tab: two, isInTerminal: true))

        #expect(!drafts[two].isOpen)
        #expect(!drafts[two].wantsKeyboard)

        drafts[one].open()
        drafts[one].gotKeyboard()
        drafts.keyboardMoved(from: KeyboardPlace(tab: two, isInTerminal: false), to: KeyboardPlace(tab: one, isInTerminal: false))

        #expect(!drafts[one].wantsKeyboard)
    }
}
