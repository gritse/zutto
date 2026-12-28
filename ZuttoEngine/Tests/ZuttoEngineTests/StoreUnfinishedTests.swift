//
//  StoreUnfinishedTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine

/// What the person did not finish, from one run to the next: a store is made, and another one
/// over the same files, as the app that starts again. Nothing is said to the first before that,
/// as nobody says that an app is ended.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct StoreUnfinishedTests {
    private let bench: Bench
    private let first = WorkspaceTab.ID(machine: Golden.records[0].id, session: "one")
    private let second = WorkspaceTab.ID(machine: Golden.records[0].id, session: "two")

    private var unfinished: FakeUnfinishedFiles {
        bench.unfinished
    }

    init() {
        bench = Bench(files: [.machines: Golden.machines])
    }

    private func attach(_ name: String, in store: ZuttoStore) throws -> MessageAttachment {
        try store.messages.files.keep(Data(name.utf8), id: UUID(), name: name)
    }

    /// Sends the message in a tab's field, as far as the sender comes.
    private func begin(_ tab: WorkspaceTab.ID, in store: ZuttoStore) throws -> Message.ID {
        let id = try #require(store.messages.inField(of: tab)?.id)

        store.messages.begin(id, in: tab)

        return id
    }

    private func text(in store: ZuttoStore, _ tab: WorkspaceTab.ID) -> String? {
        store.messages.inField(of: tab)?.text
    }

    // MARK: Messages

    @Test func aMessageThatWasWrittenIsInItsFieldInTheNextRun() throws {
        var store = bench.madeStore()
        let picture = try attach("a.png", in: store)

        store.messages.write("look", with: [picture], in: first)
        store.messages.write("run", with: [], in: second)

        store = bench.madeStore()

        let message = try #require(store.messages.inField(of: first))

        #expect(message.text == "look")
        #expect(message.files == [picture])
        #expect(message.state == .written)
        #expect(!message.mayHaveArrived)
        #expect(try Data(contentsOf: picture.file) == Data("a.png".utf8))
        #expect(text(in: store, second) == "run")
    }

    /// Its files were on their way, or it was being pasted: nobody knows how much of it is there.
    @Test func aMessageThatWasBeingSentMayHaveArrived() throws {
        var store = bench.madeStore()

        store.messages.write("look", with: [try attach("a.png", in: store)], in: first)
        _ = try begin(first, in: store)

        store = bench.madeStore()

        let message = try #require(store.messages.inField(of: first))

        #expect(message.state == .written)
        #expect(message.mayHaveArrived)
        #expect(message.files.count == 1)

        // Also when the app ends once more before anybody saw it.
        store = bench.madeStore()
        #expect(store.messages.inField(of: first)?.mayHaveArrived == true)
    }

    /// The person decided so: a message that was handed over is not brought up again.
    @Test func aMessageThatWasHandedOverIsNotMentioned() throws {
        var store = bench.madeStore()
        let picture = try attach("a.png", in: store)

        store.messages.write("look", with: [picture], in: first)
        store.messages.sent(try begin(first, in: store))

        #expect(store.messages.files.has(picture))

        store = bench.madeStore()

        #expect(store.messages.inField(of: first) == nil)
        #expect(!store.messages.files.has(picture))
    }

    /// The person was not told of it yet, as another one is in the field.
    @Test func aMessageInDoubtWaitsForItsFieldInTheNextRunToo() throws {
        var store = bench.madeStore()

        store.messages.write("the first", with: [], in: first)

        let id = try begin(first, in: store)

        store.messages.sent(id)
        store.messages.write("another", with: [], in: first)
        store.messages.doubted([id])

        store = bench.madeStore()

        #expect(text(in: store, first) == "another")

        store.messages.write("", with: [], in: first)

        #expect(text(in: store, first) == "the first")
        #expect(store.messages.inField(of: first)?.mayHaveArrived == true)
    }

    @Test func whatIsWrittenGoesWithItsMachine() throws {
        var store = bench.madeStore()
        let picture = try attach("a.png", in: store)

        store.messages.write("look", with: [picture], in: first)
        store.remove(first.machine)

        #expect(!store.messages.files.has(picture))

        store = bench.madeStore()
        #expect(store.messages.inField(of: first) == nil)
    }

    /// No machine is listed while their list is not handed out, which is no reason to forget
    /// what was written for one.
    @Test func whatIsWrittenStaysWhileTheMachinesCannotBeRead() throws {
        var store = bench.madeStore()

        store.messages.write("look", with: [], in: first)
        bench.files.closed = [.machines]

        store = bench.madeStore()
        store.becameActive()

        #expect(store.machines.isEmpty)
        #expect(text(in: store, first) == "look")

        bench.files.closed = []
        store.becameActive()

        #expect(store.machines.count == 2)
        #expect(text(in: store, first) == "look")
    }

    /// The list of machines is broken, and the person starts with an empty one: nothing is deleted.
    @Test(arguments: [true, false])
    func whatIsWrittenIsSetAsideWithTheMachines(isHandedOut: Bool) throws {
        var store = bench.madeStore()
        let picture = try attach("a.png", in: store)

        store.messages.write("look", with: [picture], in: first)

        let written = try #require(unfinished.data)

        bench.files.files[.machines] = Data("{".utf8)
        unfinished.isClosed = !isHandedOut
        store = bench.madeStore()
        store.becameActive()
        store.startOver()

        #expect(store.storage == .ready)
        #expect(unfinished.setAside == [written])
        #expect(unfinished.filesSetAside == [picture.id.uuidString])
        #expect(store.messages.inField(of: first) == nil)

        unfinished.isClosed = false
        store.becameActive()

        // What is written from now on is kept anew.
        store.newMachineForm = .sample()
        #expect(bench.madeStore().newMachineForm == .sample())
    }

    // MARK: Writing

    /// Letters are written once in a second at most, and never wait longer.
    @Test func lettersAreWrittenASecondLaterAndEverythingElseAtOnce() async throws {
        let store = bench.madeStore()

        #expect(unfinished.writes == 0)

        store.messages.write("l", with: [], in: first)
        #expect(unfinished.writes == 1)

        store.messages.write("lo", with: [], in: first)
        #expect(await eventually { bench.timing.waiting == 1 })
        store.messages.write("loo", with: [], in: first)
        #expect(unfinished.writes == 1)

        bench.timing.elapse(UnfinishedKeeper.delay)
        #expect(await eventually { unfinished.writes == 2 })
        #expect(String(decoding: unfinished.data ?? Data(), as: UTF8.self).contains(#""text":"loo""#))

        store.messages.write("loo", with: [try attach("a.png", in: store)], in: first)
        #expect(unfinished.writes == 3)

        _ = try begin(first, in: store)
        #expect(unfinished.writes == 4)
    }

    @Test(arguments: [true, false])
    func lettersAreWrittenAtOnceWhenTheAppIsNoMoreInFront(goesToTheBackground: Bool) {
        let store = bench.madeStore()

        store.becameActive()
        store.messages.write("l", with: [], in: first)
        store.messages.write("look", with: [], in: first)

        if goesToTheBackground {
            store.enteredBackground()
        } else {
            store.resignedActive()
        }

        #expect(text(in: bench.madeStore(), first) == "look")
    }

    @Test func whatCouldNotBeWrittenIsTriedAgain() {
        let store = bench.madeStore()

        unfinished.failsToWrite = true
        store.messages.write("look", with: [], in: first)
        #expect(unfinished.data == nil)

        unfinished.failsToWrite = false
        store.becameActive()

        #expect(text(in: bench.madeStore(), first) == "look")
    }

    /// Its state cannot be written, nor that it is gone: what is there is noted as behind, and keeps
    /// its file.
    @Test func aMessageThatWasSentOnAFullDiskDoesNotComeBackAsUnsent() throws {
        var store = bench.madeStore()
        let picture = try attach("a.png", in: store)

        store.messages.write("look", with: [picture], in: first)
        unfinished.failsToWrite = true

        let id = try begin(first, in: store)

        store.messages.sent(id)
        store.messages.settled([id])

        store = bench.madeStore()

        let message = try #require(store.messages.inField(of: first))

        #expect(message.mayHaveArrived)
        #expect(message.files == [picture])

        // Once there is room it is as any other.
        unfinished.failsToWrite = false
        store.messages.write("look", with: [], in: first)

        #expect(!unfinished.isUnfinishedBehind)
        #expect(!store.messages.files.has(picture))
        #expect(bench.madeStore().messages.inField(of: first)?.mayHaveArrived == false)
    }

    /// Nobody but the messages is left of a store.
    @Test func aStoreThatWentEmptiesNoFile() throws {
        var store: ZuttoStore? = bench.madeStore()
        let messages = try #require(store?.messages)

        messages.write("look", with: [], in: first)
        store = nil
        messages.write("", with: [], in: second)
        messages.write("more", with: [], in: second)

        #expect(text(in: bench.madeStore(), first) == "look")
    }

    // MARK: Reading

    @Test func filesThatNoMessageNamesAreRemovedAtTheNextLaunch() throws {
        var store = bench.madeStore()
        let used = try attach("a.png", in: store)
        let lost = try attach("b.png", in: store)

        store.messages.write("look", with: [used], in: first)
        store = bench.madeStore()

        #expect(store.messages.files.has(used))
        #expect(!store.messages.files.has(lost))
    }

    /// iOS may start the app while the phone is locked: that is not "nothing is kept".
    @Test func whatIsNotHandedOutIsReadOnceTheAppIsInFront() throws {
        var store = bench.madeStore()
        let picture = try attach("a.png", in: store)

        store.messages.write("look", with: [picture], in: first)

        let written = unfinished.data

        unfinished.isClosed = true
        store = bench.madeStore()
        store.messages.write("meanwhile", with: [], in: first)

        #expect(unfinished.data == written)
        #expect(store.messages.files.has(picture))

        unfinished.isClosed = false
        store.becameActive()

        // Nothing is taken from under the person's fingers, and nothing is lost.
        #expect(text(in: store, first) == "meanwhile")

        store.messages.write("", with: [], in: first)

        #expect(text(in: store, first) == "look")
        #expect(store.messages.files.has(picture))
    }

    @Test(arguments: ["{", #"{"format":2,"messages":7}"#])
    func aFileThatCannotBeUsedIsSetAsideAndBegunAnew(contents: String) {
        unfinished.data = Data(contents.utf8)

        let store = bench.madeStore()

        #expect(unfinished.setAside == [Data(contents.utf8)])

        store.messages.write("look", with: [], in: first)

        #expect(text(in: bench.madeStore(), first) == "look")
    }

    /// Nothing is written over it, and no file is removed that it may name.
    @Test func aFileThatCannotBeSetAsideIsLeftAsItIs() throws {
        let picture = try attach("a.png", in: bench.madeStore())

        unfinished.data = Data("{".utf8)
        unfinished.failsToSetAside = true

        let store = bench.madeStore()

        store.messages.write("look", with: [], in: first)

        #expect(text(in: store, first) == "look")
        #expect(unfinished.data == Data("{".utf8))
        #expect(store.messages.files.has(picture))
    }

    // MARK: The form of a new machine

    @Test func theFormOfANewMachineIsThereInTheNextRunUntilItIsPutAway() {
        var store = bench.madeStore()
        var draft = MachineDraft.sample()

        draft.port = "22x"
        store.newMachineForm = draft
        #expect(!store.keepsUnfinished)

        store = bench.madeStore()
        #expect(store.newMachineForm == draft)

        store.newMachineForm = nil
        #expect(bench.madeStore().newMachineForm == nil)
    }
}
