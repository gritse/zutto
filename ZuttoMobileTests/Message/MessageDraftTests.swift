//
//  MessageDraftTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What is written to a program and not sent yet.
@MainActor
struct MessageDraftTests {
    @Test func whatIsWrittenStaysWhenTheFieldGoesAndGoesWhenItIsSent() {
        var draft = MessageDraft()

        draft.open()
        draft.text = "run the tests"
        draft.close()

        #expect(!draft.isOpen)
        #expect(draft.text == "run the tests")

        draft.open()
        draft.sent()

        // The next message is written in the same field.
        #expect(draft.isOpen)
        #expect(draft.text.isEmpty)
    }

    @Test func blanksAreNoMessage() {
        var draft = MessageDraft()

        draft.text = " \n "
        #expect(draft.isBlank)

        draft.text = " a "
        #expect(!draft.isBlank)
    }

    @Test func messageThatMayNotHaveArrivedComesBackAndSaysSo() {
        var draft = MessageDraft()

        let took1 = draft.takeBack(.message("run the tests"))
        #expect(took1)
        #expect(draft.text == "run the tests")
        #expect(draft.cameBack)
        #expect(draft.isOpen)

        // The keyboard comes only on the person's word.
        #expect(!draft.wantsKeyboard)

        draft.text += " again"
        #expect(!draft.cameBack)
    }

    @Test func nothingComesBackOverWhatWasWrittenSince() {
        var draft = MessageDraft()

        draft.text = "another"

        let took2 = draft.takeBack(.message("run the tests"))
        #expect(!took2)
        #expect(draft.text == "another")

        draft.sent()
        let took3 = draft.takeBack(.message("run the tests"))
        #expect(took3)
    }

    @Test func keysInDoubtAreNoMessage() {
        var draft = MessageDraft()

        let took4 = draft.takeBack(.keys)
        #expect(!took4)
        let took5 = draft.takeBack(nil)
        #expect(!took5)
        #expect(draft == MessageDraft())
    }

    @Test func eachTabHasItsOwn() {
        let drafts = MessageDrafts()
        let tabs = ["one", "two"].map { WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: $0) }

        drafts[tabs[0]].text = "to the first"

        #expect(drafts[tabs[0]].text == "to the first")
        #expect(drafts[tabs[1]].text.isEmpty)
    }
}
