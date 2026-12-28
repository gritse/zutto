//
//  MessageDraft.swift
//  Zutto
//

import UIKit
import ZuttoEngine

/// What a screen shows of the message in a tab's field: the engine's record of it, and beside
/// it what only a screen knows.
///
/// What the engine says is read each time and never kept here, so that nothing has to be
/// moved on when a message was sent, or was not.
struct MessageDraft: Equatable {
    /// The message in the field; `nil` while nothing is in it.
    var message: Message?

    /// What became of the last message with files. Where one is that is on its way is not in
    /// here, as it would have the page drawn anew with each piece.
    var outcome: MessageSending?

    /// The files that are being made ready, and are not in the message yet.
    var preparing: [DraftAttachment] = []

    /// The files that were attached here, in the order they were chosen: they are ready in another.
    var order: [DraftAttachment.ID] = []

    /// Small pictures of the message's files.
    var previews: [DraftAttachment.ID: UIImage] = [:]

    /// What was said here, and which message was in the field then. What became of a message is
    /// no part of this.
    private var said: Said?

    private struct Said: Equatable {
        let note: MessageNote
        let message: Message.ID?
    }

    /// Whether the person opened the field, or wrote in it or sent from it as it was open.
    private(set) var isOpened = false

    /// The message in the field when the person closed it. Another one opens it: it was not sent,
    /// came back, or is from the last run.
    private var closedOver: Message.ID?

    /// Whether the field is to have the keyboard as it comes: when the person opened it, and
    /// not when its tab is only shown again.
    private(set) var wantsKeyboard = false

    /// When the last message was sent.
    var setOut: ContinuousClock.Instant?

    var text: String {
        message?.text ?? ""
    }

    var attachments: [DraftAttachment] {
        inOrder((message?.files ?? []).map { file in
            DraftAttachment(id: file.id, name: file.name, state: .ready(file), preview: previews[file.id])
        } + preparing)
    }

    /// The same in the order they were chosen, behind those that were there before.
    func inOrder<Item: Identifiable>(_ items: [Item]) -> [Item] where Item.ID == DraftAttachment.ID {
        items.filter { !order.contains($0.id) } + order.compactMap { id in items.first { $0.id == id } }
    }

    var isEmpty: Bool {
        message?.isEmpty != false && preparing.isEmpty
    }

    /// Whether there is something to send, and all of it is ready.
    var canBeSent: Bool {
        message?.isEmpty == false && preparing.isEmpty && !isLocked
    }

    /// How many more files it takes.
    var room: Int {
        MessageAttachment.countLimit - attachments.count
    }

    var isFull: Bool {
        room <= 0
    }

    /// Whether what is in the field cannot be changed: it is on its way.
    var isLocked: Bool {
        message?.state == .sending
    }

    /// What is said over the field.
    var note: MessageNote? {
        if case .failed(let failure) = outcome {
            return .notSent(failure.explanation)
        }

        // What was said before it came back was said of another one.
        if let message, message.mayHaveArrived, message.state == .written, said?.message != message.id {
            return .mayNotHaveArrived
        }

        if let said {
            return said.note
        }

        return outcome == .sent(pressedReturn: false) ? .pastedWithoutReturn : nil
    }

    mutating func say(_ note: MessageNote?) {
        said = note.map { Said(note: $0, message: message?.id) }
    }

    // MARK: The field and the keyboard

    /// Whether the field is there, in place of the row of keys: also with a message that the
    /// person has to look at, as it was not sent, may not have arrived, or is from the last run.
    /// The keyboard comes only on the person's word.
    var isOpen: Bool {
        isOpened || message.map { $0.id != closedOver } == true
    }

    mutating func open() {
        isOpened = true
        wantsKeyboard = true
    }

    /// The field goes, and what was written stays for the next time, with what was said of it.
    mutating func close() {
        closeOverMessage()
        isOpened = false
        wantsKeyboard = false
    }

    /// What is in the field now does not open it.
    mutating func closeOverMessage() {
        closedOver = message?.id
    }

    /// The person writes in the field, or sends what is there, so it is theirs: one that opened by itself, over a message
    /// to look at, stays when that is corrected.
    mutating func isWrittenIn() {
        isOpened = true
    }

    mutating func gotKeyboard() {
        isWrittenIn()
        wantsKeyboard = false
    }

    /// The keyboard was up as the tab came into sight in the place of another one. It is for
    /// the field, where that is open.
    mutating func broughtKeyboard() {
        if isOpen {
            wantsKeyboard = true
        }
    }

    // MARK: Quick taps

    /// How long a tap on the button is still the second of two quick ones, which was meant for
    /// the message that was just sent.
    static let tapDelay = Duration.milliseconds(500)

    private func isNewTap(at now: ContinuousClock.Instant) -> Bool {
        setOut.map { now - $0 >= Self.tapDelay } ?? true
    }

    /// Whether a tap means to stop the files that are on their way: what stops them took the
    /// place of what sent them.
    func canBeStopped(at now: ContinuousClock.Instant = .now) -> Bool {
        isLocked && isNewTap(at: now)
    }

    /// Whether a tap means to send this message: one that came back into the field as the last
    /// one was sent is not what a quick second tap is for.
    func isMeantToBeSent(at now: ContinuousClock.Instant = .now) -> Bool {
        canBeSent && (message?.mayHaveArrived != true || isNewTap(at: now))
    }
}
