//
//  MessageDraftTests.swift
//  ZuttoMobileTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// The field for a message in each tab, over the engine's messages.
@MainActor
struct MessageDraftTests {
    private let terminal: TabTerminal
    private let drafts: MessageDrafts
    private let tab: WorkspaceTab.ID

    init() {
        terminal = .preview()
        drafts = .of(terminal)
        tab = terminal.id
    }

    private var draft: MessageDraft {
        drafts[tab]
    }

    /// Sends the message in the field, whose files then do what the test says.
    private func begin() throws -> Message {
        let message = try #require(draft.message)

        drafts.messages.begin(message.id, in: tab)
        drafts.messages.follow(message.id, of: tab, .uploading(file: 0, of: 1, part: 0))

        return message
    }

    // MARK: Writing

    @Test func whatIsWrittenStaysWhenTheFieldGoesAndGoesWhenItIsSent() {
        drafts.open(tab)
        drafts.write("run the tests", in: tab)
        drafts.close(tab)

        #expect(!draft.isOpen)
        #expect(draft.text == "run the tests")

        drafts.open(tab)
        #expect(drafts.send(to: terminal))

        // The next message is written in the same field.
        #expect(draft.isOpen)
        #expect(draft.isEmpty)
        #expect(!draft.canBeSent)
        #expect(!drafts.send(to: terminal))
    }

    @Test func blanksAreNoMessage() {
        drafts.write(" \n ", in: tab)

        #expect(draft.text == " \n ")
        #expect(draft.isEmpty)
        #expect(!draft.canBeSent)
        #expect(!drafts.send(to: terminal))
    }

    @Test func eachTabHasItsOwn() {
        let other = WorkspaceTab.ID(machine: tab.machine, session: "other")

        drafts.write("to the first", in: tab)
        drafts.open(tab)

        #expect(drafts[other] == MessageDraft())
    }

    /// The fields are drawn anew by what they read: nobody is told of what stays.
    @Test func whatIsWrittenAgainChangesNothing() {
        drafts.open(tab)
        drafts.gotKeyboard(tab)
        drafts.write("run", in: tab)

        let before = draft

        drafts.write("run", in: tab)
        drafts.gotKeyboard(tab)

        #expect(draft == before)
    }

    /// The text view tells its last correction as it gives the keyboard up, behind the close.
    @Test func aCorrectionThatComesBehindTheClosingOpensNoField() {
        drafts.open(tab)
        drafts.write("Teh", in: tab)
        drafts.close(tab)
        drafts.write("The", in: tab)

        #expect(!draft.isOpen)
        #expect(draft.text == "The")
    }

    @Test func aFirstWordThatComesBehindTheClosingOpensNoField() {
        drafts.open(tab)
        drafts.close(tab)
        drafts.write("The", in: tab)

        #expect(!draft.isOpen)
    }

    // MARK: In doubt

    @Test func messageThatMayNotHaveArrivedComesBackAndSaysSo() {
        drafts.doubt("run the tests", in: tab)

        #expect(draft.text == "run the tests")
        #expect(draft.note == .mayNotHaveArrived)
        #expect(draft.isOpen)

        // The keyboard comes only on the person's word.
        #expect(!draft.wantsKeyboard)

        drafts.write("run the tests again", in: tab)
        #expect(draft.note == nil)
    }

    @Test func nothingComesBackOverWhatWasWrittenSince() {
        drafts.write("another", in: tab)
        drafts.doubt("run the tests", in: tab)

        #expect(draft.text == "another")

        #expect(drafts.send(to: terminal))

        #expect(draft.text == "run the tests")
    }

    /// Nothing of the tab is on screen, and each comes as soon as there is room for it.
    @Test func messagesComeBackOneAfterTheOther() {
        drafts.write("another", in: tab)
        drafts.doubt("the first", in: tab)
        drafts.doubt("the second", in: tab)

        #expect(draft.text == "another")
        #expect(draft.note == nil)

        drafts.write("", in: tab)
        #expect(draft.text == "the first")
        #expect(draft.note == .mayNotHaveArrived)

        drafts.write("", in: tab)
        #expect(draft.text == "the second")
    }

    /// The person closes the field over it: it is there the next time, and what was said of it.
    @Test func aMessageThatCameBackDoesNotHoldTheFieldOpen() {
        drafts.doubt("run the tests", in: tab)
        #expect(draft.isOpen)

        drafts.close(tab)
        #expect(!draft.isOpen)

        drafts.open(tab)
        #expect(draft.text == "run the tests")
        #expect(draft.note == .mayNotHaveArrived)
    }

    /// The keyboard comes on the person's word alone, also over what the last run left.
    @Test func theFieldIsOpenOverAMessageOfTheLastRun() {
        drafts.messages.load([Message(id: UUID(), tab: tab, text: "run the tests", files: [], state: .written)])

        #expect(draft.isOpen)
        #expect(!draft.wantsKeyboard)
        #expect(draft.note == nil)

        drafts.close(tab)
        #expect(!draft.isOpen)
        #expect(draft.text == "run the tests")
    }

    /// "Pasted. Press Return in the terminal to run it." is said over the field, which went with a
    /// message that was sent as it came back.
    @Test(arguments: [true, false])
    func theFieldStaysWhenAMessageThatCameBackIsSentAsItIs(mayHaveArrived: Bool) {
        if mayHaveArrived {
            drafts.doubt("run the tests", in: tab)
        } else {
            drafts.messages.load([Message(id: UUID(), tab: tab, text: "run the tests", files: [], state: .written)])
        }

        #expect(drafts.send(to: terminal))
        #expect(draft.isEmpty)
        #expect(draft.isOpen)

        drafts.close(tab)
        #expect(!draft.isOpen)
    }

    /// The person closed the field while a file was made ready, and it does not open by itself.
    @Test func aFileThatIsReadyOpensNoField() {
        let id = UUID()

        drafts.open(tab)
        drafts.attach([.file(URL(filePath: "/nowhere/a.txt"))], to: tab)

        let preparing = draft.preparing[0].id

        drafts.close(tab)
        drafts.prepared(AttachmentMaker.Made(attachment: MessageAttachment(id: preparing, file: URL(filePath: "/nowhere/\(id)"), name: "a.txt"), preview: nil), in: tab)

        #expect(draft.attachments.count == 1)
        #expect(!draft.isOpen)
    }

    /// It was pasted into a shell, which was said, and then the connection went.
    @Test func whatWasPastedAndMayNotHaveArrivedSaysOnlyThat() throws {
        drafts.write("ls", in: tab)
        drafts.attach("a.png", to: tab)

        let message = try begin()

        drafts.messages.follow(message.id, of: tab, .sent(pressedReturn: false))
        #expect(draft.note == .pastedWithoutReturn)

        drafts.messages.doubted([message.id])

        #expect(draft.text == "ls")
        #expect(draft.note == .mayNotHaveArrived)
    }

    /// A photo that is being made ready is a message that is written.
    @Test func nothingComesBackBesideAFileThatIsMadeReady() async throws {
        drafts.write("run the tests", in: tab)

        let sent = try #require(draft.message?.id)

        #expect(drafts.send(to: terminal))
        drafts.attach([.file(URL(filePath: "/nowhere/a.txt"))], to: tab)
        drafts.messages.doubted([sent])

        #expect(draft.text.isEmpty)

        // It cannot be read, and the field is empty again.
        #expect(await eventually { draft.text == "run the tests" })
        #expect(draft.preparing.isEmpty)
    }

    // MARK: What a message that came back says, and does to the field

    @Test func fieldStaysWhileAReturnedMessageIsCorrected() {
        drafts.doubt("run the tests", in: tab)
        #expect(draft.isOpen)

        drafts.gotKeyboard(tab)
        drafts.write("run the tests!", in: tab)
        #expect(draft.isOpen)
    }

    @Test func fieldStaysWhileAFailedMessageIsCorrected() throws {
        drafts.open(tab)
        drafts.write("look", in: tab)
        drafts.attach("a.png", to: tab)

        let message = try #require(draft.message)

        drafts.messages.begin(message.id, in: tab)
        drafts.messages.follow(message.id, of: tab, .uploading(file: 0, of: 1, part: 0))
        drafts.close(tab)
        drafts.messages.follow(message.id, of: tab, .failed(SendingFailure(.lost)))
        #expect(draft.isOpen)

        drafts.gotKeyboard(tab)
        drafts.write("look!", in: tab)
        #expect(draft.isOpen)
    }

    @Test func secondOfTwoQuickTapsSendsNothingElse() {
        drafts.open(tab)
        drafts.write("another", in: tab)
        drafts.doubt("run the tests", in: tab)

        #expect(drafts.send(to: terminal))
        #expect(!drafts.send(to: terminal))
        #expect(draft.text == "run the tests")
    }

    @Test func aReturnedMessageAlwaysSaysThatItMayHaveArrived() async throws {
        drafts.write("run the tests", in: tab)

        let sent = try #require(draft.message?.id)

        #expect(drafts.send(to: terminal))
        drafts.attach([.file(URL(filePath: "/nowhere/a.txt"))], to: tab)
        drafts.messages.doubted([sent])

        #expect(await eventually { draft.text == "run the tests" })
        #expect(await eventually { draft.preparing.isEmpty })
        #expect(draft.note == .mayNotHaveArrived)
    }

    @Test func aReturnedMessageThatIsSentAgainSaysNothingOfTheTryBefore() throws {
        drafts.write("look", in: tab)
        drafts.attach("a.png", to: tab)

        let first = try #require(draft.message)

        drafts.messages.begin(first.id, in: tab)
        drafts.messages.follow(first.id, of: tab, .sent(pressedReturn: true))
        drafts.messages.doubted([first.id])
        #expect(draft.note == .mayNotHaveArrived)

        let second = try #require(draft.message)

        drafts.messages.begin(second.id, in: tab)
        drafts.messages.follow(second.id, of: tab, .uploading(file: 0, of: 1, part: 0))
        #expect(draft.note == nil, "while its files go")

        drafts.close(tab)
        drafts.messages.follow(second.id, of: tab, .sent(pressedReturn: true))
        drafts.open(tab)
        #expect(draft.isEmpty)
        #expect(draft.note == nil, "over an empty field")
    }

    @Test func aStoppedSecondTryStillSaysThatTheFirstMayHaveArrived() throws {
        drafts.write("look", in: tab)
        drafts.attach("a.png", to: tab)

        let first = try #require(draft.message)

        drafts.messages.begin(first.id, in: tab)
        drafts.messages.follow(first.id, of: tab, .sent(pressedReturn: true))
        drafts.messages.doubted([first.id])

        let second = try #require(draft.message)

        drafts.messages.begin(second.id, in: tab)
        drafts.messages.follow(second.id, of: tab, .uploading(file: 0, of: 1, part: 0))
        drafts.messages.follow(second.id, of: tab, nil)
        #expect(draft.note == .mayNotHaveArrived)
    }

    // MARK: Files

    @Test func aMessageWithFilesStaysUntilItWasSent() throws {
        drafts.write("look", in: tab)

        let picture = drafts.attach("a.png", to: tab)

        #expect(draft.canBeSent)

        let message = try begin()

        #expect(draft.text == "look")
        #expect(draft.attachments.map(\.ready) == [picture])
        #expect(draft.isLocked)
        #expect(!draft.canBeSent)

        drafts.messages.follow(message.id, of: tab, .sent(pressedReturn: true))

        #expect(draft.isEmpty)
        #expect(!draft.isLocked)
        #expect(draft.note == nil)
    }

    /// Corrected while it went, it stayed in the field afterwards and looked as if it was not
    /// sent.
    @Test func whatIsOnItsWayStaysAsItIs() throws {
        drafts.write("lok", in: tab)

        let picture = drafts.attach("a.png", to: tab)
        let message = try begin()

        drafts.write("look", in: tab)
        drafts.remove(picture.id, from: tab)
        drafts.attach([.file(URL(filePath: "/nowhere/b.txt"))], to: tab)

        #expect(draft.text == "lok")
        #expect(draft.attachments.count == 1)

        // One that was not sent can be corrected again.
        drafts.messages.follow(message.id, of: tab, .failed(SendingFailure(.lost)))
        drafts.write("look", in: tab)

        #expect(draft.text == "look")
        #expect(draft.note == nil)
    }

    /// The page with its terminal is drawn by what it asks here, and not with each piece.
    @Test func aPieceOfAFileChangesNothingInTheDraft() throws {
        drafts.write("look", in: tab)
        drafts.attach("a.png", to: tab)

        let message = try begin()
        let changes = Changes()

        withObservationTracking {
            _ = draft
        } onChange: {
            changes.count.withLock { $0 += 1 }
        }

        drafts.messages.follow(message.id, of: tab, .uploading(file: 0, of: 1, part: 0.5))
        drafts.messages.follow(message.id, of: tab, .pasting)
        #expect(changes.count.withLock { $0 } == 0)

        drafts.messages.follow(message.id, of: tab, .sent(pressedReturn: true))
        #expect(changes.count.withLock { $0 } == 1)
    }

    private nonisolated final class Changes: Sendable {
        let count = Mutex(0)
    }

    /// It was one photo without a word, which is taken out: nothing is left that was not sent.
    @Test func whatWasNotSentIsSaidOfNoOtherMessage() throws {
        let picture = drafts.attach("a.png", to: tab)

        drafts.messages.follow(try begin().id, of: tab, .failed(SendingFailure(.lost)))
        #expect(draft.note?.isWarning == true)

        drafts.remove(try #require(draft.attachments.first).id, from: tab)

        #expect(draft.note == nil)
        #expect(!draft.attachments.contains { $0.id == picture.id })

        drafts.doubt("run the tests", in: tab)
        #expect(draft.note == .mayNotHaveArrived)
    }

    @Test func aMessageThatWasNotSentIsStillThereAndSaysWhy() throws {
        drafts.write("look", in: tab)
        drafts.attach("a.png", to: tab)
        drafts.messages.follow(try begin().id, of: tab, .failed(SendingFailure(.lost)))

        #expect(draft.text == "look")
        #expect(draft.attachments.count == 1)
        #expect(draft.note == .notSent(SendingFailure(.lost).explanation))
        #expect(draft.isOpen)
        #expect(draft.canBeSent)
    }

    @Test func whatWasPastedWithoutReturnIsSaidUntilTheNextIsWritten() throws {
        drafts.write("ls", in: tab)
        drafts.attach("a.png", to: tab)
        drafts.messages.follow(try begin().id, of: tab, .sent(pressedReturn: false))

        #expect(draft.note == .pastedWithoutReturn)

        drafts.write("p", in: tab)

        #expect(draft.note == nil)
    }

    @Test func theSecondOfTwoQuickTapsOnSendStopsNothing() throws {
        let now = ContinuousClock.now
        var draft = draft

        #expect(!draft.canBeStopped(at: now))

        draft.message = Message(id: UUID(), tab: tab, text: "look", files: [], state: .sending)
        draft.setOut = now

        #expect(!draft.canBeStopped(at: now + .milliseconds(200)))
        #expect(draft.canBeStopped(at: now + .milliseconds(500)))

        draft.message = nil

        #expect(!draft.canBeStopped(at: now + .seconds(1)))
    }

    @Test func whatWasTakenOutWhileItWasMadeReadyStaysOut() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        defer { try? FileManager.default.removeItem(at: folder) }

        let sources = ["a.txt", "b.txt"].map { folder.appending(path: $0) }

        for source in sources {
            try Data("text".utf8).write(to: source)
        }

        drafts.attach(sources.map(AttachmentSource.file), to: tab)

        #expect(draft.attachments.count == 2)
        #expect(!draft.canBeSent)

        drafts.remove(try #require(draft.attachments.first?.id), from: tab)

        #expect(await eventually { draft.preparing.isEmpty })
        #expect(draft.attachments.map(\.name) == ["b.txt"])
        #expect(draft.canBeSent)
    }

    /// A photo that never comes from iCloud: a file in another tab waited for it, too.
    @Test(.timeLimit(.minutes(1)))
    func aFileThatNeverComesHoldsUpNoOther() async throws {
        let other = WorkspaceTab.ID(machine: tab.machine, session: "other")
        let copies = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        var isCancelled = false

        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)

        defer { try? FileManager.default.removeItem(at: copies) }

        let drafts = MessageDrafts(drafts.messages) { source in
            guard source.name != "never.jpg" else {
                try? await Task.sleep(for: .seconds(1000))
                isCancelled = Task.isCancelled

                throw CancellationError()
            }

            // The later one is here first.
            if source.name == "1.txt" {
                try await Task.sleep(for: .milliseconds(200))
            }

            let copy = copies.appending(path: UUID().uuidString)

            try Data(source.name.utf8).write(to: copy)

            return .file(copy, name: source.name)
        }

        func files(_ names: String...) -> [AttachmentSource] {
            names.map { .file(URL(filePath: "/nowhere/" + $0)) }
        }

        drafts.attach(files("never.jpg", "1.txt", "2.txt"), to: tab)
        drafts.attach(files("3.txt"), to: other)

        #expect(await eventually { drafts[other].canBeSent })
        #expect(await eventually { drafts[tab].preparing.count == 1 })

        // In the order they were chosen, whichever was ready first.
        #expect(drafts[tab].attachments.map(\.name) == ["never.jpg", "1.txt", "2.txt"])
        #expect(drafts[tab].message?.files.map(\.name) == ["1.txt", "2.txt"])
        #expect(!drafts[tab].canBeSent)

        drafts.remove(try #require(drafts[tab].attachments.first).id, from: tab)

        #expect(drafts[tab].canBeSent)
        #expect(await eventually { isCancelled })
        #expect(drafts[tab].note == nil)
    }

    @Test func aMessageTakesTenFilesAndSaysSo() {
        drafts.attach((0..<12).map { AttachmentSource.file(URL(filePath: "/nowhere/\($0).txt")) }, to: tab)

        #expect(draft.attachments.count == 10)
        #expect(draft.room == 0)
        #expect(draft.note == .tooMany)
    }

    /// The button that adds files was off then, without a word.
    @Test func whyNoMoreFilesCanBeAddedIsSaidAtTheTap() {
        #expect(drafts.canAttach(to: tab))

        for number in 0..<10 {
            #expect(drafts.canAttach(to: tab))
            drafts.attach("\(number).txt", to: tab)
        }

        #expect(draft.note == nil)
        #expect(!drafts.canAttach(to: tab))
        #expect(draft.note == .tooMany)

        drafts.remove(draft.attachments[0].id, from: tab)
        #expect(draft.note == nil)
        #expect(drafts.canAttach(to: tab))
    }
}
