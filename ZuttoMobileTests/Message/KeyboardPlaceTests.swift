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

    private func terminalTakesKeyboard(of tab: WorkspaceTab.ID) {
        drafts.keyboardMoved(from: KeyboardPlace(tab: tab, isInTerminal: false), to: KeyboardPlace(tab: tab, isInTerminal: true))
    }

    @Test func aTapOnTheTerminalClosesTheField() {
        drafts[one].open()
        drafts[one].gotKeyboard()
        drafts[one].write("run")
        terminalTakesKeyboard(of: one)

        #expect(!drafts[one].isOpen)
        #expect(drafts[one].text == "run")
    }

    /// A message came back while the person typed in the terminal. After a sheet, or once the
    /// app was left, the terminal has the keyboard again: nobody tapped it.
    @Test func theFieldStaysWhenTheTerminalHasBackWhatItHad() {
        let took = drafts[one].takeBack(.message("run the tests"), terminalHasKeyboard: true)

        #expect(took)

        terminalTakesKeyboard(of: one)

        #expect(drafts[one].isOpen)

        // Once the person wrote in the field, a tap on the terminal is one.
        drafts[one].gotKeyboard()
        terminalTakesKeyboard(of: one)

        #expect(!drafts[one].isOpen)
    }

    @Test func aMessageThatWasNotSentStaysBesideTheTerminalToo() {
        drafts[one].write("look")
        drafts[one].wasNotSent("Not sent: the connection was lost.", terminalHasKeyboard: true)
        terminalTakesKeyboard(of: one)

        #expect(drafts[one].isOpen)
    }

    @Test func theFieldThatCameWithoutAKeyboardGoesWithATap() {
        let took = drafts[one].takeBack(.message("run the tests"))

        #expect(took)

        terminalTakesKeyboard(of: one)

        #expect(!drafts[one].isOpen)
    }

    @Test func theKeyboardBroughtAlongByASwipeIsForTheOpenField() {
        drafts[two].open()
        drafts[two].gotKeyboard()
        drafts[two].write("run")
        drafts.keyboardMoved(from: KeyboardPlace(tab: one, isInTerminal: true), to: KeyboardPlace(tab: two, isInTerminal: false))

        #expect(drafts[two].wantsKeyboard)

        // The terminal is painted, and has the keyboard first.
        terminalTakesKeyboard(of: two)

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
