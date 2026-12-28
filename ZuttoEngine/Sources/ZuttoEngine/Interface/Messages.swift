//
//  Messages.swift
//  ZuttoEngine
//

public import Foundation
public import Observation

/// The messages the person writes in the tabs, until each is known to have arrived. A screen shows what is in a tab's
/// field and writes into it; what becomes of a message that was sent the engine finds out by itself, whether or not
/// anything of it is on screen.
///
/// As all that is typed, none of it goes through the store's state.
@MainActor @Observable
public final class Messages {
    private var book = MessageBook()

    /// Where the message of a tab is that is on its way. It changes many times in a second, so whoever reads the
    /// messages or an outcome is not told of it.
    private var underWay: [WorkspaceTab.ID: MessageSending] = [:] {
        didSet {
            let sends = !underWay.isEmpty

            if sends != isSending {
                isSending = sends
            }
        }
    }

    /// Whether a message with files is on its way, in any tab, until each was pasted, failed or was stopped: for a
    /// screen that is not to go dark meanwhile, as a phone that locks itself lets go of the connection.
    public private(set) var isSending = false

    /// What became of the last message of a tab that had files.
    private var outcomes: [WorkspaceTab.ID: MessageSending] = [:]

    /// Where their files are: one is written there before it goes into a message.
    public nonisolated let files: MessageFiles

    /// The catalog each tab was listed in when something was written there, by its id: only that one's word says
    /// that the tab is gone.
    @ObservationIgnored private(set) var catalogs: [WorkspaceTab.ID: String] = [:]

    /// Says the id of the catalog that lists a tab, when that is known.
    @ObservationIgnored var catalog: (WorkspaceTab.ID) -> String? = { _ in nil }

    /// Called when a message changed, came or went. It says whether what is kept says so by now.
    @ObservationIgnored var onChange: () -> Bool = { true }

    /// Files no message has any more, while what is kept may name them.
    @ObservationIgnored private var unwanted: [MessageAttachment] = []

    @ObservationIgnored private let makeID: () -> UUID

    init(makeID: @escaping () -> UUID = UUID.init, files: MessageFiles) {
        self.makeID = makeID
        self.files = files
    }

    // MARK: The field

    /// What is in a tab's field: `nil` when that is empty. While it is `.sending` it stays as it is.
    public func inField(of tab: WorkspaceTab.ID) -> Message? {
        book.inField(of: tab)
    }

    /// Whether a tab's field has something that was not sent, or is still on its way.
    func isUnsent(in tab: WorkspaceTab.ID) -> Bool {
        inField(of: tab)?.isEmpty == false
    }

    /// Whether a message to one of a machine's tabs was not sent: it goes when the machine is removed.
    public func hasUnsent(on machine: Machine.ID) -> Bool {
        book.messages.contains { $0.tab.machine == machine && isUnsent(in: $0.tab) }
    }

    /// Puts a text and files into a tab's field, in the place of what is there. A file that is not among them any
    /// more is removed. Nothing happens while the message in the field is on its way.
    public func write(_ text: String, with files: [MessageAttachment], in tab: WorkspaceTab.ID) {
        if book.inField(of: tab)?.state != .sending {
            noteCatalog(of: tab)
            take(.write(text, files: files, in: tab))
        }
    }

    /// Files are being made ready for a tab's field, or none any more. Meanwhile it is not empty: no message comes back
    /// into it.
    public func awaitFiles(_ awaits: Bool, in tab: WorkspaceTab.ID) {
        noteCatalog(of: tab)
        take(.awaitFiles(awaits, in: tab))
    }

    // MARK: In doubt

    /// The oldest message of a tab that may not have arrived and is not back in its field. It is never sent again by
    /// itself.
    ///
    /// It was sent right before the connection went, or right before its tab's screen was closed: then it is known a few
    /// seconds later, and only when it stays so, as the machine is asked how its side ended. One that was written in the
    /// tab's field goes back there by itself as soon as nothing is in it (`Message.mayHaveArrived`). One that a screen
    /// sent from a field of its own (`TabTerminal.send(_:)`) stays here until it was put away, or its tab is gone.
    public func inDoubt(in tab: WorkspaceTab.ID) -> Message? {
        book.first(.inDoubt, in: tab)
    }

    /// A message in doubt is not wanted back, or a screen has it.
    public func putAway(_ id: Message.ID) {
        take(.drop(id))
    }

    // MARK: Sending

    /// Where a tab's message with files is on its way, or what became of the last one; `nil` when there is none, or
    /// it was stopped or put away.
    public func sending(in tab: WorkspaceTab.ID) -> MessageSending? {
        underWay[tab] ?? outcomes[tab]
    }

    /// What became of a tab's last message with files, `.sent` or `.failed`, until it was put away or the next one is
    /// sent; of one without files only that it was refused. A screen that reads this alone is not drawn anew with each
    /// step of an upload.
    public func outcome(in tab: WorkspaceTab.ID) -> MessageSending? {
        outcomes[tab]
    }

    /// What became of a tab's last message with files was dealt with.
    public func putAwayOutcome(in tab: WorkspaceTab.ID) {
        if outcomes[tab] != nil {
            outcomes[tab] = nil
        }
    }

    /// Where a message is on its way; `nil`: it was stopped. The message goes with it. Nothing is said of one that is
    /// not on its way any more, as its tab is gone.
    func follow(_ id: Message.ID, of tab: WorkspaceTab.ID, _ sending: MessageSending?) {
        guard book[id]?.state == .sending else {
            return
        }

        guard sending?.isUnderWay != true else {
            underWay[tab] = sending

            return
        }

        if case .sent = sending {
            take(.sent(id))
        } else {
            take(.notSent(id))
        }

        underWay[tab] = nil
        outcomes[tab] = sending
    }

    /// The message in a tab's field did not set out, and stays there.
    func refuse(_ failure: SendingFailure, in tab: WorkspaceTab.ID) {
        outcomes[tab] = .failed(failure)
    }

    /// The message in a tab's field is on its way.
    func begin(_ id: Message.ID, in tab: WorkspaceTab.ID) {
        putAwayOutcome(in: tab)
        take(.send(id))
    }

    /// Notes a text that was in no field as sent.
    func handOver(_ text: String, in tab: WorkspaceTab.ID) -> Message.ID {
        noteCatalog(of: tab)
        take(.handOver(text, in: tab))

        return book.messages.last?.id ?? makeID()
    }

    func sent(_ id: Message.ID) {
        take(.sent(id))
    }

    func doubted(_ ids: [Message.ID]) {
        take(.doubted(ids))
    }

    func settled(_ ids: [Message.ID]) {
        take(.settled(ids))
    }

    // MARK: Between two runs

    /// The messages the next run is to have: those that were not sent, or not finished being sent, or that may not
    /// have arrived. One that was handed over is not among them, nor one that a screen sent from a field of its own.
    var unfinished: [Message] {
        book.messages.filter { $0.state != .sent && $0.isFromTheField }
    }

    /// Takes what the last run left.
    func load(_ found: [Message], from catalogs: [WorkspaceTab.ID: String] = [:]) {
        self.catalogs.merge(catalogs) { now, _ in now }
        take(.load(found))
    }

    /// Lets go of every message and leaves the files where they are.
    func letGo() {
        book = MessageBook()
        catalogs = [:]
        underWay = [:]
        outcomes = [:]
        unwanted = []
    }

    private func noteCatalog(of tab: WorkspaceTab.ID) {
        if let catalog = catalog(tab) {
            catalogs[tab] = catalog
        }
    }

    /// Forgets the messages of tabs that are gone.
    ///
    /// - Parameter isGone: Whether a tab is, that was in the catalog of this id.
    /// - Returns: Those tabs.
    func forget(where isGone: (WorkspaceTab.ID, String?) -> Bool) -> Set<WorkspaceTab.ID> {
        let gone = Set(book.messages.map(\.tab)).union(outcomes.keys).filter { isGone($0, catalogs[$0]) }

        guard !gone.isEmpty else {
            return []
        }

        // A file that is still being made ready makes a message of its own once it is, and goes as this
        // one does: by the word of the same catalog.
        let awaited = gone.filter(book.awaitsFiles)

        take(.forget(gone))

        for tab in gone {
            underWay[tab] = nil
            outcomes[tab] = nil

            if !awaited.contains(tab) {
                catalogs[tab] = nil
            }
        }

        return gone
    }

    private func take(_ event: MessageEvent) {
        var next = book

        unwanted += next.take(event, newID: makeID)

        // Nobody is told of what changes nothing.
        guard next != book else {
            return
        }

        book = next

        // Where that could not be written they stay, for the next change or the next run.
        if onChange() {
            unwanted.forEach(files.remove)
            unwanted = []
        }
    }
}
