//
//  MessageBookTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// What becomes of a message, by its state and by what happens: the table over
/// `MessageBook`, every state with every event.
nonisolated struct MessageBookTests {
    private static let tab = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "one")
    private static let other = WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: "two")
    private static let id = UUID()
    private static let newID = UUID()
    private static let file = MessageAttachment(file: URL(filePath: "/a.png"), name: "a.png")

    /// The next one, which is written while the first is on its way.
    private static let next = UUID()

    /// A book with one message in a state, reached as it is in the app. One in doubt stays so only
    /// while another is written, so there is one then.
    private static func book(_ state: Message.State, isDoubted: Bool = false) -> MessageBook {
        var book = MessageBook()

        _ = book.take(.write("look", files: [file], in: tab)) { id }

        if state != .written {
            _ = book.take(.send(id)) { newID }
        }

        if state == .inDoubt {
            _ = book.take(.write("another", files: [], in: tab)) { next }
        }

        if isDoubted || state == .inDoubt {
            _ = book.take(.doubted([id])) { newID }
        }

        if state == .sent || state == .inDoubt {
            _ = book.take(.sent(id)) { newID }
        }

        return book
    }

    /// What an event makes of the message: its state, whether it has another id, or that it
    /// is gone.
    enum Outcome: Equatable {
        case stays
        case becomes(Message.State)
        case isWrittenAgain(mayHaveArrived: Bool)
        case goes
    }

    static let table: [(state: Message.State, event: MessageEvent, outcome: Outcome)] = [
        (.written, .send(id), .becomes(.sending)),
        (.written, .sent(id), .stays),
        (.written, .notSent(id), .stays),
        (.written, .doubted([id]), .stays),
        (.written, .settled([id]), .stays),
        (.written, .drop(id), .stays),
        (.written, .write("", files: [], in: tab), .goes),
        (.written, .forget([tab]), .goes),

        (.sending, .send(id), .stays),
        (.sending, .sent(id), .becomes(.sent)),
        (.sending, .notSent(id), .isWrittenAgain(mayHaveArrived: false)),
        (.sending, .settled([id]), .stays),
        (.sending, .drop(id), .stays),
        (.sending, .write("", files: [], in: tab), .stays),
        (.sending, .forget([tab]), .goes),

        (.sent, .send(id), .stays),
        (.sent, .sent(id), .stays),
        (.sent, .notSent(id), .stays),
        // Its field is empty.
        (.sent, .doubted([id]), .isWrittenAgain(mayHaveArrived: true)),
        (.sent, .settled([id]), .goes),
        (.sent, .drop(id), .stays),
        (.sent, .write("", files: [], in: tab), .stays),
        (.sent, .forget([tab]), .goes),

        // Another message is in its field.
        (.inDoubt, .send(id), .stays),
        (.inDoubt, .sent(id), .stays),
        (.inDoubt, .notSent(id), .stays),
        (.inDoubt, .doubted([id]), .stays),
        // What the person was told is not taken back.
        (.inDoubt, .settled([id]), .stays),
        (.inDoubt, .drop(id), .goes),
        (.inDoubt, .write("more", files: [], in: tab), .stays),
        (.inDoubt, .write("", files: [], in: tab), .isWrittenAgain(mayHaveArrived: true)),
        (.inDoubt, .forget([tab]), .goes),
    ]

    @Test(arguments: table.indices)
    func eventMakesOfAMessageWhatTheTableSays(row: Int) {
        let (state, event, outcome) = Self.table[row]
        let before = Self.book(state)
        var book = before
        let unwanted = book.take(event) { Self.newID }
        let message = book[Self.id] ?? book[Self.newID]

        switch outcome {
        case .stays:
            #expect(message == before[Self.id])

        case .becomes(let next):
            #expect(message?.id == Self.id)
            #expect(message?.state == next)

        case .isWrittenAgain(let mayHaveArrived):
            #expect(message?.id == Self.newID)
            #expect(message?.state == .written)
            #expect(message?.mayHaveArrived == mayHaveArrived)

        case .goes:
            #expect(message == nil)
        }

        // Its files go with it, and never sooner.
        #expect(unwanted == (outcome == .goes ? [Self.file] : []))

        if let message {
            #expect(message.text == "look")
            #expect(message.files == [Self.file])
        }
    }

    /// The connection can go right behind the last Return, and be known before the sender
    /// says that it sent the message.
    @Test func aDoubtThatComesWhileItIsSentWaitsForTheSendersWord() {
        var sent = Self.book(.sending, isDoubted: true)

        #expect(sent.messages.map(\.state) == [.sending])

        _ = sent.take(.sent(Self.id)) { Self.newID }

        #expect(sent.inField(of: Self.tab)?.id == Self.newID)
        #expect(sent.inField(of: Self.tab)?.mayHaveArrived == true)

        // Cut short, it is in the field, and no doubt is left of it: neither the one before
        // nor one that comes seconds later, when it was sent again.
        var cut = Self.book(.sending, isDoubted: true)

        _ = cut.take(.notSent(Self.id)) { Self.newID }
        #expect(cut.inField(of: Self.tab)?.mayHaveArrived == false)

        _ = cut.take(.send(Self.newID)) { UUID() }
        _ = cut.take(.doubted([Self.id])) { UUID() }
        _ = cut.take(.sent(Self.newID)) { UUID() }

        #expect(cut.messages.map(\.state) == [.sent])
    }

    @Test func aMessageInDoubtIsNotPutOverWhatIsInTheField() {
        var book = Self.book(.inDoubt)

        #expect(book.inField(of: Self.tab)?.text == "another")
        #expect(book.first(.inDoubt, in: Self.tab)?.id == Self.id)

        // Blanks are nothing that is missed.
        _ = book.take(.write(" \n", files: [], in: Self.tab)) { Self.newID }

        #expect(book.messages.map(\.text) == ["look"])
        #expect(book.inField(of: Self.tab)?.id == Self.newID)

        // Changed, it is a message like any other.
        _ = book.take(.write("look again", files: [Self.file], in: Self.tab)) { UUID() }

        #expect(book.inField(of: Self.tab)?.mayHaveArrived == false)
    }

    /// A photo that is being made ready belongs to a message that is written.
    @Test func aMessageInDoubtWaitsForTheFilesThatAreMadeReady() {
        var book = Self.book(.sent)

        _ = book.take(.awaitFiles(true, in: Self.tab)) { Self.newID }
        _ = book.take(.doubted([Self.id])) { Self.newID }

        #expect(book.inField(of: Self.tab) == nil)

        _ = book.take(.awaitFiles(false, in: Self.tab)) { Self.newID }

        #expect(book.inField(of: Self.tab)?.id == Self.newID)
    }

    /// A screen has a field of its own, which the engine does not know.
    @Test func aMessageThatWasInNoFieldStaysInDoubtUntilItIsPutAway() {
        var book = MessageBook()

        _ = book.take(.handOver("look", in: Self.tab)) { Self.id }
        _ = book.take(.doubted([Self.id])) { Self.newID }

        #expect(book.inField(of: Self.tab) == nil)
        #expect(book.first(.inDoubt, in: Self.tab)?.id == Self.id)

        _ = book.take(.drop(Self.id)) { Self.newID }

        #expect(book.messages.isEmpty)
    }

    /// The next message, written while one is on its way: neither is lost, whatever becomes of
    /// the first.
    @Test(arguments: [true, false])
    func oneCanBeWrittenBesideOneThatIsOnItsWay(isSent: Bool) {
        var book = Self.book(.sending)

        _ = book.take(.write("and then?", files: [], in: Self.tab)) { Self.next }

        #expect(book.inField(of: Self.tab)?.id == Self.id)
        #expect(book.first(.written, in: Self.tab)?.id == Self.next)

        _ = book.take(isSent ? .sent(Self.id) : .notSent(Self.id)) { Self.newID }

        #expect(book.inField(of: Self.tab)?.id == (isSent ? Self.next : Self.newID))
        #expect(book[Self.next]?.text == "and then?")
    }

    /// What is in the field is blank, and another one is written behind it.
    @Test func aBlankBesideAWrittenOneTakesNothingAlong() {
        var book = MessageBook()
        let ids = (0..<5).map { _ in UUID() }

        _ = book.take(.write("old", files: [], in: Self.tab)) { ids[0] }
        _ = book.take(.send(ids[0])) { UUID() }
        _ = book.take(.sent(ids[0])) { UUID() }
        _ = book.take(.write("first", files: [], in: Self.tab)) { ids[1] }
        _ = book.take(.send(ids[1])) { UUID() }
        _ = book.take(.write("the next one", files: [], in: Self.tab)) { ids[2] }
        _ = book.take(.doubted([ids[0]])) { UUID() }
        _ = book.take(.notSent(ids[1])) { ids[3] }
        _ = book.take(.write(" ", files: [], in: Self.tab)) { UUID() }

        #expect(book.messages.contains { $0.text == "the next one" })
    }

    @Test func eachTabHasItsOwn() {
        var book = Self.book(.written)

        _ = book.take(.write("there", files: [], in: Self.other)) { Self.newID }

        #expect(book.inField(of: Self.tab)?.text == "look")
        #expect(book.inField(of: Self.other)?.text == "there")

        let unwanted = book.take(.forget([Self.tab])) { UUID() }

        #expect(unwanted == [Self.file])
        #expect(book.messages.map(\.tab) == [Self.other])
    }

    @Test func aFileThatIsTakenOutGoesAtOnce() {
        var book = Self.book(.written)
        let second = MessageAttachment(file: URL(filePath: "/b.png"), name: "b.png")
        let added = book.take(.write("look", files: [Self.file, second], in: Self.tab)) { UUID() }
        let removed = book.take(.write("look", files: [second], in: Self.tab)) { UUID() }

        #expect(added.isEmpty)
        #expect(removed == [Self.file])
        #expect(book.messages.map(\.id) == [Self.id])
    }
}
