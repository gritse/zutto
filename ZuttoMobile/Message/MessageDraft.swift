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

    /// Where a message with files is on its way, or what became of the last one.
    var sending: MessageSending?

    /// The files that are being made ready, and are not in the message yet.
    var preparing: [DraftAttachment] = []

    /// Small pictures of the message's files.
    var previews: [DraftAttachment.ID: UIImage] = [:]

    /// What was said of the message here. What became of it is said of itself.
    var said: MessageNote?

    /// Whether the person opened the field.
    private(set) var isOpened = false

    /// The message that came back into the field, and over which the person closed it.
    private var closedOver: Message.ID?

    /// Whether the field is to have the keyboard as it comes: when the person opened it, and
    /// not when its tab is only shown again.
    private(set) var wantsKeyboard = false

    /// When the files of the message set out.
    var setOut: ContinuousClock.Instant?

    var text: String {
        message?.text ?? ""
    }

    var attachments: [DraftAttachment] {
        (message?.files ?? []).map { file in
            DraftAttachment(id: file.id, name: file.name, state: .ready(file), preview: previews[file.id])
        } + preparing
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

    /// Whether what is in the field cannot be changed: it is on its way.
    var isLocked: Bool {
        message?.state == .sending
    }

    /// What is said over the field.
    var note: MessageNote? {
        let note = said ?? outcome

        // That it was pasted was said of a message before it came back.
        if message?.mayHaveArrived == true, note == nil || note == .pastedWithoutReturn {
            return .mayNotHaveArrived
        }

        return note
    }

    /// What there is to say of what became of the last message with files.
    private var outcome: MessageNote? {
        switch sending {
        case .failed(let failure): .notSent(failure.explanation)
        case .sent(pressedReturn: false): .pastedWithoutReturn
        case .sent, .uploading, .pasting, nil: nil
        }
    }

    // MARK: The field and the keyboard

    /// Whether the field is there, in place of the row of keys: also with a message that was
    /// not sent, or may not have arrived, which the person has to look at. The keyboard comes
    /// only on the person's word.
    var isOpen: Bool {
        if case .failed = sending {
            return true
        }

        return isOpened || message.map { $0.mayHaveArrived && $0.id != closedOver } == true
    }

    mutating func open() {
        isOpened = true
        wantsKeyboard = true
    }

    /// The field goes, and what was written stays for the next time, with what was said of it.
    mutating func close() {
        said = note
        closedOver = message?.id
        isOpened = false
        wantsKeyboard = false
    }

    mutating func gotKeyboard() {
        wantsKeyboard = false
    }

    /// The keyboard was up as the tab came into sight in the place of another one. It is for
    /// the field, where that is open.
    mutating func broughtKeyboard() {
        if isOpen {
            wantsKeyboard = true
        }
    }

    // MARK: Stopping

    /// How long what stops a message does nothing: it takes the place of what sends one, and
    /// the second of two quick taps is meant for that.
    static let stopDelay = Duration.milliseconds(500)

    /// Whether a tap means to stop the files that are on their way.
    func canBeStopped(at now: ContinuousClock.Instant = .now) -> Bool {
        isLocked && (setOut.map { now - $0 >= Self.stopDelay } ?? true)
    }
}
