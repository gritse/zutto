//
//  ClipboardSheetItemTests.swift
//  ZuttoTests
//

import SwiftUI
import Testing
@testable import Zutto

/// What the clipboard's sheet says, and what it is told apart by.
struct ClipboardSheetItemTests {
    @Test func headingNamesTheTabAndTheMachine() {
        #expect(ClipboardSheetItem.sample().title == "A program in “nvim notes.md” wants to read the clipboard. This is what it would get.")
        #expect(ClipboardSheetItem.sample(machine: "Playground").title == "A program in “nvim notes.md” on Playground wants to read the clipboard. This is what it would get.")
        #expect(ClipboardSheetItem.sample(.write).title == "A program in “nvim notes.md” wants to replace the clipboard with this.")
    }

    @Test func longTextIsShownInPartAndSaysHowMuchMoreThereIs() {
        let text = String(repeating: "é", count: ClipboardSheetItem.shownLimit + 5)
        let item = ClipboardSheetItem.sample(text: text)

        #expect(item.shownText.count == ClipboardSheetItem.shownLimit)
        #expect(item.notShown == 5)
        #expect(item.moreText == "and 5 more characters")
        #expect(ClipboardSheetItem.sample().moreText == nil)
    }

    @Test func newerQuestionIsAnotherSheet() {
        let tab = tabID(1, 1)
        let first = ClipboardSheetItem(tab: tab, question: ClipboardQuestion(number: 1, kind: .read, text: "a"), tabLabel: "t", machine: nil)
        let second = ClipboardSheetItem(tab: tab, question: ClipboardQuestion(number: 2, kind: .read, text: "a"), tabLabel: "t", machine: nil)
        let moved = ClipboardSheetItem(tab: tabID(2, 1), question: ClipboardQuestion(number: 1, kind: .read, text: "a"), tabLabel: "t", machine: nil)

        #expect(first.id != second.id)
        #expect(first.id != moved.id)
    }

    /// The tab's label is often the program's own title: one line, and not too long.
    @Test func labelIsOneShortLine() {
        let long = String(repeating: "x", count: 100)

        #expect(ClipboardSheetItem.sample(tabLabel: "vim\nrm -rf ~").tabLabel == "vim")
        #expect(ClipboardSheetItem.sample(tabLabel: long).tabLabel == String(repeating: "x", count: 39) + "…")
        #expect(ClipboardSheetItem.sample(tabLabel: long).tabLabel.count == ClipboardSheetItem.labelLimit)
    }

    @Test func passwordIsHiddenWithItsLength() {
        let item = ClipboardSheetItem.sample(text: "hunter2", isConcealed: true)

        #expect(item.isConcealed)
        #expect(item.concealedText == "Hidden: it is marked as a password (7 characters).")
    }

    /// Return allows nothing: Allow takes ⌘Return or a click, Deny Esc, and none of
    /// them anything at first.
    @Test func allowNeedsCommandReturnAndDenyIsEscape() {
        #expect(ClipboardSheet.allowKey.key == .return)
        #expect(ClipboardSheet.allowKey.modifiers == .command)
        #expect(ClipboardSheet.allowKey != KeyboardShortcut.defaultAction)
        #expect(ClipboardSheet.denyKey == KeyboardShortcut.cancelAction)
        #expect(ClipboardSheet.armDelay == .milliseconds(300))
    }
}
