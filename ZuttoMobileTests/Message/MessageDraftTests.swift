//
//  MessageDraftTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What is written to a program and not sent yet.
@MainActor
struct MessageDraftTests {
    @Test func whatIsWrittenStaysWhenTheFieldGoesAndGoesWhenItIsSent() {
        var draft = MessageDraft()

        draft.open()
        draft.write("run the tests")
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

        draft.write(" \n ")
        #expect(draft.isBlank)

        draft.write(" a ")
        #expect(!draft.isBlank)
    }

    @Test func messageThatMayNotHaveArrivedComesBackAndSaysSo() {
        var draft = MessageDraft()

        let took1 = draft.takeBack(.message("run the tests"))
        #expect(took1)
        #expect(draft.text == "run the tests")
        #expect(draft.note == .mayNotHaveArrived)
        #expect(draft.isOpen)

        // The keyboard comes only on the person's word.
        #expect(!draft.wantsKeyboard)

        draft.write(draft.text + " again")
        #expect(draft.note == nil)
    }

    @Test func nothingComesBackOverWhatWasWrittenSince() {
        var draft = MessageDraft()

        draft.write("another")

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

    /// A file that is ready, by its name.
    private func file(_ name: String) -> DraftAttachment {
        let id = UUID()

        return DraftAttachment(id: id, name: name, state: .ready(MessageAttachment(id: id, file: URL(filePath: "/" + name), name: name)))
    }

    @Test func aMessageWithFilesStaysUntilItWasSent() {
        var draft = MessageDraft()
        let picture = file("a.png")

        draft.write("look")
        draft.attach(DraftAttachment(id: picture.id))

        // Not before the picture is ready.
        #expect(!draft.canBeSent)

        let isWanted = draft.prepared(picture)
        #expect(isWanted)
        #expect(draft.canBeSent)

        draft.begin()
        #expect(draft.text == "look")
        #expect(draft.attachments == [picture])

        draft.sent()

        #expect(draft.text.isEmpty)
        #expect(draft.attachments.isEmpty)
    }

    /// Corrected while it went, it stayed in the field afterwards and looked as if it was not
    /// sent.
    @Test func whatIsOnItsWayStaysAsItIs() {
        var draft = MessageDraft()

        draft.write("lok")
        draft.attach(file("a.png"))
        draft.begin()

        #expect(draft.isLocked)

        draft.write("look")

        #expect(draft.text == "lok")

        draft.sent()

        #expect(!draft.isLocked)
        #expect(draft.text.isEmpty)

        // One that was not sent can be corrected again.
        draft.write("lok")
        draft.attach(file("b.png"))
        draft.begin()
        draft.wasNotSent("Not sent: the connection was lost.")
        draft.write("look")

        #expect(draft.text == "look")
    }

    @Test func theSecondOfTwoQuickTapsOnSendStopsNothing() {
        var draft = MessageDraft()
        let now = ContinuousClock.now

        #expect(!draft.canBeStopped(at: now))

        draft.write("look")
        draft.attach(file("a.png"))
        draft.begin(at: now)

        #expect(!draft.canBeStopped(at: now + .milliseconds(200)))
        #expect(draft.canBeStopped(at: now + .milliseconds(500)))

        draft.wasNotSent()

        #expect(!draft.canBeStopped(at: now + .seconds(1)))
    }

    @Test func aMessageThatWasNotSentIsStillThereAndSaysWhy() {
        var draft = MessageDraft()

        draft.write("look")
        draft.attach(file("a.png"))
        draft.begin()
        draft.close()
        draft.wasNotSent("Not sent: the connection was lost.")

        #expect(draft.text == "look")
        #expect(draft.attachments.count == 1)
        #expect(draft.note == .notSent("Not sent: the connection was lost."))
        #expect(draft.isOpen)
        #expect(draft.canBeSent)
    }

    @Test func aMessageThatMayNotHaveArrivedComesBackWithItsFiles() {
        var draft = MessageDraft()
        let picture = file("a.png")

        draft.write("look")
        draft.attach(picture)
        draft.begin()
        draft.sent()

        let took = draft.takeBack(.message("look"))
        #expect(took)
        #expect(draft.attachments == [picture])

        // A later one, without files, comes back alone.
        draft.begin()
        draft.sent()
        draft.write("and?")
        draft.sent()

        let tookTheNext = draft.takeBack(.message("and?"))
        #expect(tookTheNext)
        #expect(draft.attachments.isEmpty)
    }

    @Test func whatWasTakenOutWhileItWasMadeReadyStaysOut() {
        var draft = MessageDraft()
        let picture = file("a.png")

        draft.attach(DraftAttachment(id: picture.id))
        draft.remove(picture.id)

        let isWanted = draft.prepared(picture)
        #expect(!isWanted)
        #expect(draft.isEmpty)
    }

    @Test func aMessageTakesTenFilesAndSaysSo() {
        let drafts = MessageDrafts()
        let tab = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "one")

        drafts.attach((0..<12).map { AttachmentSource.file(URL(filePath: "/nowhere/\($0).txt")) }, to: tab)

        #expect(drafts[tab].attachments.count == 10)
        #expect(drafts[tab].room == 0)
        #expect(drafts[tab].note == .tooMany)
    }

    @Test func eachTabHasItsOwn() {
        let drafts = MessageDrafts()
        let tabs = ["one", "two"].map { WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: $0) }

        drafts[tabs[0]].write("to the first")

        #expect(drafts[tabs[0]].text == "to the first")
        #expect(drafts[tabs[1]].text.isEmpty)
    }
}
