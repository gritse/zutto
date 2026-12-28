//
//  MessageDrafts.swift
//  Zutto
//

import Foundation
import Observation
import ZuttoEngine

/// What is written in each tab and not sent yet, while the app runs, with the files that go
/// with it.
@Observable
final class MessageDrafts {
    private var drafts: [WorkspaceTab.ID: MessageDraft] = [:]

    /// The files being made ready, one after the other: a large photo takes much memory.
    @ObservationIgnored private var making: Task<Void, Never>?

    subscript(tab: WorkspaceTab.ID) -> MessageDraft {
        get {
            drafts[tab] ?? MessageDraft()
        }

        set {
            drafts[tab] = newValue
        }
    }

    /// Attaches what the person chose, as far as the message takes it.
    func attach(_ sources: [AttachmentSource], to tab: WorkspaceTab.ID) {
        let taken = sources.prefix(max(self[tab].room, 0)).map { (id: UUID(), source: $0) }

        for (id, source) in taken {
            self[tab].attach(DraftAttachment(id: id, name: source.name))
        }

        if taken.count < sources.count {
            self[tab].note = .tooMany
        }

        making = Task { [making] in
            await making?.value

            for (id, source) in taken {
                await prepare(source, id: id, for: tab)
            }
        }
    }

    private func prepare(_ source: AttachmentSource, id: UUID, for tab: WorkspaceTab.ID) async {
        guard self[tab].attachments.contains(where: { $0.id == id }) else {
            return
        }

        do {
            let made = try await AttachmentMaker.make(source, id: id)
            let attachment = DraftAttachment(id: id, name: source.name, state: .ready(made.attachment), preview: made.preview)

            if !self[tab].prepared(attachment) {
                AttachmentMaker.remove(made.attachment)
            }
        } catch {
            self[tab].remove(id)
            self[tab].note = error as? AttachmentMaker.Trouble == .tooLarge ? .tooLarge : .unreadable
        }
    }

    func remove(_ id: DraftAttachment.ID, from tab: WorkspaceTab.ID) {
        let removed = self[tab].attachments.filter { $0.id == id }

        self[tab].remove(id)
        discard(removed)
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
            self[new.tab].close()
        }
    }

    /// Sends what stands in a tab's field at this moment, once what is being written there was
    /// ended. What is dictated behind it is the next message's.
    ///
    /// - Returns: Whether it was sent, or is on its way.
    func send(from field: MessageFieldHandle, to terminal: TabTerminal) -> Bool {
        var isSent = false

        field.settle { text in
            self[terminal.id].write(text)
            isSent = send(to: terminal)

            return self[terminal.id].text
        }

        return isSent
    }

    /// Sends what is written in a terminal's tab. What is refused stays in the field.
    ///
    /// - Returns: Whether it was sent, or is on its way.
    func send(to terminal: TabTerminal) -> Bool {
        let draft = self[terminal.id]
        let files = draft.attachments.compactMap(\.ready)

        guard draft.canBeSent, !draft.isLocked else {
            return false
        }

        let isTaken = terminal.send(draft.text, with: files) { [weak self] end in
            self?.ended(end, on: terminal)
        }

        guard isTaken else {
            return false
        }

        if files.isEmpty {
            sent(in: terminal.id)
        } else {
            self[terminal.id].begin()
        }

        return true
    }

    /// A message with files is over. The engine says so itself, whatever is on screen: a
    /// view that watched for it missed one now and then, and the field stayed locked.
    private func ended(_ end: MessageSending?, on terminal: TabTerminal) {
        switch end {
        case .sent(let pressedReturn):
            sent(in: terminal.id)

            if !pressedReturn {
                self[terminal.id].note = .pastedWithoutReturn
            }

        case .failed(let failure):
            self[terminal.id].wasNotSent(failure.explanation)

        case .uploading, .pasting, nil:
            self[terminal.id].wasNotSent()
        }

        terminal.sending = nil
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

    /// The files of the message before go only now: that one can no longer come back.
    private func sent(in tab: WorkspaceTab.ID) {
        let before = self[tab].last?.attachments ?? []

        self[tab].sent()
        discard(before)
    }

    private func discard(_ attachments: [DraftAttachment]) {
        for attachment in attachments.compactMap(\.ready) {
            AttachmentMaker.remove(attachment)
        }
    }
}
