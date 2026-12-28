//
//  MessageDrafts.swift
//  Zutto
//

import Foundation
import Observation
import UIKit
import ZuttoEngine

/// The fields for a message, one for each tab: what is written there is the engine's
/// (`Messages`), which keeps it, sends it and knows what became of it; what is beside it on a
/// screen is kept here while the app runs.
@Observable
final class MessageDrafts {
    @ObservationIgnored let messages: Messages

    private var drafts: [WorkspaceTab.ID: MessageDraft] = [:]

    /// The files being made ready, each by itself: one that never comes from iCloud holds up no
    /// other.
    @ObservationIgnored private var preparing: [DraftAttachment.ID: Task<Void, Never>] = [:]

    /// What is made of them, one after the other: a large photo takes much memory.
    @ObservationIgnored private var making: Task<Void, Never>?

    @ObservationIgnored private var isStopped = false

    @ObservationIgnored private let load: (AttachmentSource) async throws -> AttachmentMaker.Loaded

    /// - Parameter load: Brings a file here.
    init(_ messages: Messages, load: @escaping (AttachmentSource) async throws -> AttachmentMaker.Loaded = AttachmentMaker.load) {
        self.messages = messages
        self.load = load
    }

    private(set) subscript(tab: WorkspaceTab.ID) -> MessageDraft {
        get {
            var draft = drafts[tab] ?? MessageDraft()

            draft.message = messages.inField(of: tab)
            draft.outcome = messages.outcome(in: tab)

            return draft
        }

        set {
            var draft = newValue

            draft.message = nil
            draft.outcome = nil

            if draft != drafts[tab] {
                drafts[tab] = draft
            }
        }
    }

    // MARK: The field

    func open(_ tab: WorkspaceTab.ID) {
        self[tab].open()
    }

    func close(_ tab: WorkspaceTab.ID) {
        self[tab].close()
    }

    func gotKeyboard(_ tab: WorkspaceTab.ID) {
        self[tab].gotKeyboard()
    }

    /// The person tapped the terminal, to type there, or another tab is shown. That the terminal
    /// has the keyboard again after a sheet, or as its tab is opened, closes no field: it may
    /// have come with a message the person has to look at.
    func keyboardMoved(from old: KeyboardPlace, to new: KeyboardPlace) {
        if old.tab != new.tab {
            if old.isInTerminal {
                self[new.tab].broughtKeyboard()
            }
        } else if new.taps > old.taps {
            close(new.tab)
        }
    }

    /// The person writes. What is on its way stays as it is: what became of it is said of the
    /// text that was sent.
    func write(_ text: String, in tab: WorkspaceTab.ID) {
        let draft = self[tab]

        guard !draft.isLocked, draft.text != text else {
            return
        }

        messages.write(text, with: draft.message?.files ?? [], in: tab)

        // What the field tells of as it goes, a last correction, does not bring it back.
        if draft.isOpen {
            self[tab].isWrittenIn()
        } else {
            self[tab].closeOverMessage()
        }

        say(nil, in: tab)
    }

    /// Says something of the message, in the place of what was said before.
    private func say(_ note: MessageNote?, in tab: WorkspaceTab.ID) {
        messages.putAwayOutcome(in: tab)
        self[tab].say(note)
    }

    // MARK: The files

    /// Whether files can be added now. Where the message has as many as it takes, it says so.
    func canAttach(to tab: WorkspaceTab.ID) -> Bool {
        let draft = self[tab]

        if draft.isFull, !draft.isLocked {
            say(.tooMany, in: tab)
        }

        return !draft.isFull && !draft.isLocked
    }

    /// Attaches what the person chose, as far as the message takes it.
    func attach(_ sources: [AttachmentSource], to tab: WorkspaceTab.ID) {
        let draft = self[tab]

        guard !draft.isLocked else {
            return
        }

        self[tab].isWrittenIn()

        let taken = sources.prefix(max(draft.room, 0)).map { (id: UUID(), source: $0) }

        self[tab].preparing += taken.map { DraftAttachment(id: $0.id, name: $0.source.name) }
        self[tab].order += taken.map(\.id)
        messages.awaitFiles(!self[tab].preparing.isEmpty, in: tab)
        say(taken.count < sources.count ? .tooMany : nil, in: tab)

        for (id, source) in taken {
            preparing[id] = Task {
                await prepare(source, id: id, for: tab)
                preparing[id] = nil
            }
        }
    }

    private func prepare(_ source: AttachmentSource, id: UUID, for tab: WorkspaceTab.ID) async {
        do {
            let loaded = try await load(source)

            guard isAwaited(id, in: tab) else {
                AttachmentMaker.discard(loaded)

                return
            }

            prepared(try await make(loaded, id: id), in: tab)
        } catch {
            // Nobody misses one that was taken out meanwhile.
            guard isAwaited(id, in: tab) else {
                return
            }

            // First, as a message may come back into the empty field then.
            say(MessageNote(error), in: tab)
            isPrepared(id, in: tab)
        }
    }

    private func isAwaited(_ id: DraftAttachment.ID, in tab: WorkspaceTab.ID) -> Bool {
        !isStopped && self[tab].preparing.contains { $0.id == id }
    }

    /// Makes nothing ready any more, for a demo that is left, and returns once nothing is: what the system still
    /// loads then, or what is being made, comes into no message, and leaves no file.
    func stop() async {
        isStopped = true

        let tasks = Array(preparing.values)

        tasks.forEach { $0.cancel() }

        for task in tasks {
            await task.value
        }
    }

    /// Makes what is sent of what was brought here, behind the ones before.
    private func make(_ loaded: AttachmentMaker.Loaded, id: UUID) async throws -> AttachmentMaker.Made {
        let own = Task { [making, files = messages.files] in
            await making?.value

            return try await AttachmentMaker.make(loaded, id: id, in: files)
        }

        making = Task {
            _ = try? await own.value
        }

        return try await own.value
    }

    /// One was made ready. It may have been taken out meanwhile.
    func prepared(_ made: AttachmentMaker.Made, in tab: WorkspaceTab.ID) {
        let draft = self[tab]

        guard !isStopped, draft.preparing.contains(where: { $0.id == made.attachment.id }) else {
            messages.files.remove(made.attachment)

            return
        }

        messages.write(draft.text, with: draft.inOrder((draft.message?.files ?? []) + [made.attachment]), in: tab)

        // A field the person closed meanwhile stays closed.
        if !draft.isOpen {
            self[tab].closeOverMessage()
        }

        isPrepared(made.attachment.id, in: tab)
        self[tab].previews[made.attachment.id] = made.preview
    }

    /// A file is in the message now, or never will be.
    private func isPrepared(_ id: DraftAttachment.ID, in tab: WorkspaceTab.ID) {
        self[tab].preparing.removeAll { $0.id == id }
        messages.awaitFiles(!self[tab].preparing.isEmpty, in: tab)
    }

    func remove(_ id: DraftAttachment.ID, from tab: WorkspaceTab.ID) {
        let draft = self[tab]

        guard !draft.isLocked else {
            return
        }

        preparing.removeValue(forKey: id)?.cancel()
        self[tab].previews[id] = nil

        // What was said was said of the message with this file.
        say(nil, in: tab)

        if let message = draft.message {
            messages.write(message.text, with: message.files.filter { $0.id != id }, in: tab)
        }

        isPrepared(id, in: tab)
    }

    /// Makes the small pictures again that a message has none of, as it came back, and lets go of
    /// those of the files that are not in the field any more.
    func loadPreviews(in tab: WorkspaceTab.ID) async {
        let draft = self[tab]
        let files = Set((draft.message?.files ?? []).map(\.id))

        self[tab].previews = draft.previews.filter { files.contains($0.key) }

        for file in draft.message?.files ?? [] where file.isPicture && draft.previews[file.id] == nil {
            let preview = await AttachmentMaker.preview(of: file)

            if self[tab].message?.files.contains(file) == true {
                self[tab].previews[file.id] = preview
            }
        }
    }

    // MARK: Sending

    /// Sends what stands in a tab's field at this moment, once what is being written there was
    /// ended. What is dictated behind it is the next message's.
    ///
    /// - Returns: Whether it was sent, or is on its way.
    func send(from field: MessageFieldHandle, to terminal: TabTerminal) -> Bool {
        var isSent = false

        field.settle { text in
            write(text, in: terminal.id)

            // The engine may have put another one there meanwhile.
            if self[terminal.id].text == text {
                isSent = send(to: terminal)
            }

            return self[terminal.id].text
        }

        return isSent
    }

    /// Sends what is written in a terminal's tab. What is refused stays in the field.
    ///
    /// - Returns: Whether it was sent, or is on its way.
    func send(to terminal: TabTerminal) -> Bool {
        guard self[terminal.id].isMeantToBeSent(), terminal.sendMessage() else {
            return false
        }

        // The field is theirs from now on: one that opened by itself, over a message of the last run,
        // does not go with it, as it says there what became of that.
        self[terminal.id].isWrittenIn()
        self[terminal.id].say(nil)
        self[terminal.id].setOut = .now

        return true
    }

    /// Stops a message whose files are on their way.
    ///
    /// - Returns: Whether the tap was taken for that: not right after the one that sent it.
    func stop(_ terminal: TabTerminal) -> Bool {
        guard self[terminal.id].canBeStopped() else {
            return false
        }

        terminal.stopSending()

        return true
    }
}
