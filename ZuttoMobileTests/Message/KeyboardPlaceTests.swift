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
    private let drafts = MessageDrafts(Messages(files: MessageFiles(folder: URL(filePath: "/nowhere"))))
    private let one = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "one")
    private let two = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "two")

    private func terminalHasKeyboard(of tab: WorkspaceTab.ID, afterATap isTapped: Bool) {
        drafts.keyboardMoved(
            from: KeyboardPlace(tab: tab, isInTerminal: false),
            to: KeyboardPlace(tab: tab, isInTerminal: true, taps: isTapped ? 1 : 0)
        )
    }

    /// The message in a tab's field is sent, and fails.
    private func fail(_ tab: WorkspaceTab.ID) {
        guard let message = drafts.messages.inField(of: tab) else {
            return
        }

        drafts.messages.begin(message.id, in: tab)
        drafts.messages.follow(message.id, of: tab, .failed(SendingFailure(.lost)))
    }

    @Test func aTapOnTheTerminalClosesTheField() {
        drafts.open(one)
        drafts.gotKeyboard(one)
        drafts.write("run", in: one)
        terminalHasKeyboard(of: one, afterATap: true)

        #expect(!drafts[one].isOpen)
        #expect(drafts[one].text == "run")
    }

    /// After a sheet, once the app was left, or as the tab is opened again and its terminal is
    /// painted: nobody tapped it, and the person has yet to read what the field says.
    @Test func theFieldStaysWhenTheTerminalHasItsKeyboardBack() {
        drafts.doubt("run the tests", in: one)

        #expect(drafts[one].isOpen)

        terminalHasKeyboard(of: one, afterATap: false)

        #expect(drafts[one].isOpen)

        // The terminal has it already, and is tapped.
        drafts.keyboardMoved(from: KeyboardPlace(tab: one, isInTerminal: true), to: KeyboardPlace(tab: one, isInTerminal: true, taps: 1))

        #expect(!drafts[one].isOpen)
    }

    /// A tap closes that field too, and what was said is still said in it.
    @Test func aMessageThatWasNotSentStaysInSightToo() {
        drafts.write("look", in: two)
        fail(two)
        terminalHasKeyboard(of: two, afterATap: false)

        #expect(drafts[two].isOpen)

        terminalHasKeyboard(of: two, afterATap: true)

        #expect(!drafts[two].isOpen)
        #expect(drafts[two].note == .notSent(SendingFailure(.lost).explanation))
    }

    @Test func theKeyboardBroughtAlongByASwipeIsForTheOpenField() {
        drafts.open(two)
        drafts.gotKeyboard(two)
        drafts.write("run", in: two)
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

        drafts.open(one)
        drafts.gotKeyboard(one)
        drafts.keyboardMoved(from: KeyboardPlace(tab: two, isInTerminal: false), to: KeyboardPlace(tab: one, isInTerminal: false))

        #expect(!drafts[one].wantsKeyboard)
    }
}
