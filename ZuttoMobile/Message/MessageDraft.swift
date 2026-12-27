//
//  MessageDraft.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// What the person writes to the program in a tab, with its pictures and files, until it is
/// sent.
struct MessageDraft: Equatable {
    /// A message that was handed over.
    struct Sent: Equatable {
        var text: String
        var attachments: [DraftAttachment]
    }

    private(set) var text = ""

    private(set) var attachments: [DraftAttachment] = []

    /// What is said of it.
    var note: MessageNote?

    /// Whether the field is there, in place of the row of keys.
    private(set) var isOpen = false

    /// Whether the field is to have the keyboard as it comes: when the person opened it, and
    /// not when its tab is only shown again.
    private(set) var wantsKeyboard = false

    /// Whether the field came by itself while the terminal had the keyboard, which stays
    /// there, and comes back there after a sheet and after the app was left.
    private(set) var isBesideTerminal = false

    /// The message whose files are on their way. It stays in the field until it was sent, and
    /// as it is.
    private(set) var onItsWay: Sent?

    /// When its files set out.
    private var setOut: ContinuousClock.Instant?

    /// The one with files that was sent last, which comes back when it may not have arrived.
    private(set) var last: Sent?

    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isEmpty: Bool {
        isBlank && attachments.isEmpty
    }

    /// Whether there is something to send, and all of it is ready.
    var canBeSent: Bool {
        !isEmpty && attachments.allSatisfy { $0.ready != nil }
    }

    /// How many more files it takes.
    var room: Int {
        MessageAttachment.countLimit - attachments.count
    }

    /// Whether what is in the field cannot be changed: it is on its way.
    var isLocked: Bool {
        onItsWay != nil
    }

    /// The person writes. What is on its way stays as it is: what became of it is said of the
    /// text that was sent, which is then taken out of the field.
    mutating func write(_ written: String) {
        guard !isLocked, written != text else {
            return
        }

        text = written
        note = nil
    }

    // MARK: The field and the keyboard

    mutating func open() {
        isOpen = true
        wantsKeyboard = true
    }

    /// The field is there without the person's doing, with a message they have to look at.
    private mutating func openByItself(terminalHasKeyboard: Bool) {
        guard !isOpen else {
            return
        }

        isOpen = true
        isBesideTerminal = terminalHasKeyboard
    }

    /// The field goes, and what was written stays for the next time.
    mutating func close() {
        isOpen = false
        wantsKeyboard = false
        isBesideTerminal = false
    }

    mutating func gotKeyboard() {
        wantsKeyboard = false
        isBesideTerminal = false
    }

    /// The terminal has the keyboard: the person tapped it, to type there, and the field goes.
    /// It stays when the keyboard was the terminal's all along and only came back, or is on its
    /// way to the field.
    mutating func terminalTookKeyboard() {
        if !isBesideTerminal, !wantsKeyboard {
            close()
        }
    }

    /// The keyboard was up as the tab came into sight in the place of another one. It is for
    /// the field, where that is open.
    mutating func broughtKeyboard() {
        if isOpen {
            wantsKeyboard = true
        }
    }

    // MARK: The files

    mutating func attach(_ attachment: DraftAttachment) {
        attachments.append(attachment)
        note = nil
    }

    /// One was made ready. It may have been taken out meanwhile.
    ///
    /// - Returns: Whether it is still wanted.
    mutating func prepared(_ attachment: DraftAttachment) -> Bool {
        guard let index = attachments.firstIndex(where: { $0.id == attachment.id }) else {
            return false
        }

        attachments[index] = attachment

        return true
    }

    mutating func remove(_ id: DraftAttachment.ID) {
        attachments.removeAll { $0.id == id }
    }

    // MARK: Sending

    /// How long what stops a message does nothing: it takes the place of what sends one, and
    /// the second of two quick taps is meant for that.
    static let stopDelay = Duration.milliseconds(500)

    /// The files are on their way.
    mutating func begin(at now: ContinuousClock.Instant = .now) {
        onItsWay = Sent(text: text, attachments: attachments)
        setOut = now
        note = nil
    }

    /// Whether a tap means to stop the files that are on their way.
    func canBeStopped(at now: ContinuousClock.Instant = .now) -> Bool {
        setOut.map { now - $0 >= Self.stopDelay } ?? false
    }

    /// The message was handed over, and goes. The field stays, for the next one.
    mutating func sent() {
        let message = onItsWay ?? Sent(text: text, attachments: [])
        let gone = Set(message.attachments.map(\.id))

        onItsWay = nil
        setOut = nil
        last = message.attachments.isEmpty ? nil : message
        attachments.removeAll { gone.contains($0.id) }
        text = ""
        note = nil
    }

    /// It was stopped, or not sent, and is still in the field.
    mutating func wasNotSent(_ reason: LocalizedStringResource? = nil, terminalHasKeyboard: Bool = false) {
        onItsWay = nil
        setOut = nil

        if let reason {
            note = .notSent(reason)
            openByItself(terminalHasKeyboard: terminalHasKeyboard)
        }
    }

    /// Puts a message back that may not have arrived, never over what was written since.
    ///
    /// - Returns: Whether it did.
    mutating func takeBack(_ input: DoubtfulInput?, terminalHasKeyboard: Bool = false) -> Bool {
        guard case .message(let message) = input, isEmpty, onItsWay == nil else {
            return false
        }

        text = message

        if let last, last.text == message {
            attachments = last.attachments
        }

        last = nil
        note = .mayNotHaveArrived
        openByItself(terminalHasKeyboard: terminalHasKeyboard)

        return true
    }
}
