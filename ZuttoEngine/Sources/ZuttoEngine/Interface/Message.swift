//
//  Message.swift
//  ZuttoEngine
//

public import Foundation

/// What the person writes to the program in a tab, with its pictures and files, from its first letter until it is
/// known to have arrived.
public nonisolated struct Message: Identifiable, Hashable, Sendable {
    /// Another one for each try to send it: what is said late of a try before is said of no message there is.
    public let id: UUID

    public let tab: WorkspaceTab.ID

    public internal(set) var text: String

    /// Its files, on this phone. They are the engine's once they are in a message: they go with it.
    public internal(set) var files: [MessageAttachment]

    public internal(set) var state: State

    /// Whether it was sent before, and may have arrived then: it came back into the field, and nobody has changed it
    /// since. Sent once more and stopped, it still may have.
    public internal(set) var mayHaveArrived = false

    /// Whether it was written in a tab's field, where it goes back to. One a screen sent from a field of its own is for
    /// that screen to put back.
    var isFromTheField = true

    /// Whether it was said to be in doubt while it was still being sent: whether it is, the end of the sending
    /// decides.
    var isDoubted = false

    /// How far it is.
    public enum State: Hashable, Sendable {
        /// In its tab's field, and not sent.
        case written

        /// Its files are on their way, or its parts are being pasted. What it says stays as it is.
        case sending

        /// It was handed over, and the session has said nothing since that shows that it arrived.
        case sent

        /// The connection went right after it, and it may not have arrived.
        case inDoubt
    }

    /// Whether it says nothing: no letter in it and no file.
    public var isEmpty: Bool {
        files.isEmpty && text.allSatisfy(\.isWhitespace)
    }

    /// The same message to be written on, under another id.
    func writtenAgain(as id: UUID, mayHaveArrived: Bool) -> Message {
        Message(id: id, tab: tab, text: text, files: files, state: .written, mayHaveArrived: mayHaveArrived)
    }
}
