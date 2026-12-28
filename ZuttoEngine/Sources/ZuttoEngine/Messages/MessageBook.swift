//
//  MessageBook.swift
//  ZuttoEngine
//

internal import Foundation

/// The messages there are, in the order they were begun, and what an event makes of
/// them. What does not fit a message's state changes nothing:
///
/// | | `written` | `sending` | `sent` | `inDoubt` |
/// |---|---|---|---|---|
/// | written on | the new text and files; gone when nothing is left | | | |
/// | `send` | `sending` | | | |
/// | `sent` | | `sent`; `inDoubt` when that was said meanwhile | | |
/// | `notSent` | | `written`, under another id | | |
/// | `doubted` | | noted | `inDoubt` | |
/// | `settled` | | | gone | |
/// | its field is empty | | | | `written`, under another id |
/// | `drop` | | | | gone |
///
/// So the sender has the last word on a message it still sends. One that was cut short is in
/// the field again and has another id by the time the connection's end is told of it, and
/// what is told of the id before is told of nothing. One whose Return was pressed is in doubt,
/// though that may be known a moment before the sender says that it sent it.
///
/// A message in doubt goes back into its field by itself, the oldest first, as soon as nothing
/// is there: no screen has to be there for it.
///
/// A tab can have one that is on its way beside one that is written. Several that are
/// written are in the field one after the other.
nonisolated struct MessageBook: Equatable, Sendable {
    private(set) var messages: [Message] = []

    /// The tabs for whose fields files are being made ready.
    private var awaitingFiles: Set<WorkspaceTab.ID> = []

    /// What is in a tab's field: the message that is on its way, or the first that is written.
    func inField(of tab: WorkspaceTab.ID) -> Message? {
        first(.sending, in: tab) ?? first(.written, in: tab)
    }

    /// The first message of a tab in a state.
    func first(_ state: Message.State, in tab: WorkspaceTab.ID) -> Message? {
        messages.first { $0.tab == tab && $0.state == state }
    }

    /// Whether files are being made ready for a tab's field.
    func awaitsFiles(_ tab: WorkspaceTab.ID) -> Bool {
        awaitingFiles.contains(tab)
    }

    /// Whether something the person has for a tab was not sent, or may not have arrived, or is on its way: also a
    /// file that is not ready, and what waits for the field meanwhile.
    func hasUnsent(in tab: WorkspaceTab.ID) -> Bool {
        tabsWithUnsent.contains(tab)
    }

    /// The tabs of which that is so.
    var tabsWithUnsent: Set<WorkspaceTab.ID> {
        awaitingFiles.union(messages.filter { $0.state != .sent && !$0.isEmpty }.map(\.tab))
    }

    subscript(id: Message.ID) -> Message? {
        messages.first { $0.id == id }
    }

    /// - Parameter newID: Makes the id of a message that is begun, or written again.
    /// - Returns: The files no message has any more.
    mutating func take(_ event: MessageEvent, newID: () -> Message.ID) -> [MessageAttachment] {
        let before = messages.flatMap(\.files)

        apply(event, newID)
        giveBackWhatIsInDoubt(newID)

        let kept = Set(messages.flatMap(\.files).map(\.id))

        return before.filter { !kept.contains($0.id) }
    }

    private mutating func apply(_ event: MessageEvent, _ newID: () -> Message.ID) {
        switch event {
        case .write(let text, let files, let tab):
            write(text, files, in: tab, newID)

        case .awaitFiles(true, let tab):
            awaitingFiles.insert(tab)

        case .awaitFiles(false, let tab):
            awaitingFiles.remove(tab)

        case .send(let id):
            change(id, in: .written) { $0.state = .sending }

        case .handOver(let text, let tab):
            messages.append(Message(id: newID(), tab: tab, text: text, files: [], state: .sent, isFromTheField: false))

        // Behind what this run has: the person may write in that field already.
        case .load(let found):
            messages += found.filter { self[$0.id] == nil }

        case .drop(let id):
            messages.removeAll { $0.id == id && $0.state == .inDoubt }

        case .sent(let id):
            change(id, in: .sending) {
                $0.state = $0.isDoubted ? .inDoubt : .sent
                $0.isDoubted = false
            }

        case .notSent(let id):
            change(id, in: .sending) { $0 = $0.writtenAgain(as: newID(), mayHaveArrived: $0.mayHaveArrived) }

        case .doubted(let ids):
            for id in ids {
                change(id, in: .sending) { $0.isDoubted = true }
                change(id, in: .sent) { $0.state = .inDoubt }
            }

        case .settled(let ids):
            messages.removeAll { ids.contains($0.id) && $0.state == .sent }

        case .forget(let tabs):
            messages.removeAll { tabs.contains($0.tab) }
            awaitingFiles.subtract(tabs)
        }
    }

    /// What may not have arrived is in its field again, where nothing is. Blanks alone are no
    /// message anybody misses.
    private mutating func giveBackWhatIsInDoubt(_ newID: () -> Message.ID) {
        for doubt in messages where doubt.state == .inDoubt && doubt.isFromTheField {
            let isFieldTaken = messages.contains { message in
                message.tab == doubt.tab && (message.state == .sending || message.state == .written && !message.isEmpty)
            }

            guard !isFieldTaken, !awaitingFiles.contains(doubt.tab) else {
                continue
            }

            messages.removeAll { $0.tab == doubt.tab && $0.state == .written }
            change(doubt.id, in: .inDoubt) { $0 = $0.writtenAgain(as: newID(), mayHaveArrived: true) }
        }
    }

    private mutating func write(_ text: String, _ files: [MessageAttachment], in tab: WorkspaceTab.ID, _ newID: () -> Message.ID) {
        let isNothing = text.isEmpty && files.isEmpty

        guard let written = first(.written, in: tab) else {
            if !isNothing {
                messages.append(Message(id: newID(), tab: tab, text: text, files: files, state: .written))
            }

            return
        }

        guard !isNothing else {
            messages.removeAll { $0.id == written.id }

            return
        }

        guard written.text != text || written.files != files else {
            return
        }

        change(written.id, in: .written) {
            $0.text = text
            $0.files = files
            $0.mayHaveArrived = false
        }
    }

    private mutating func change(_ id: Message.ID, in state: Message.State, _ change: (inout Message) -> Void) {
        if let index = messages.firstIndex(where: { $0.id == id && $0.state == state }) {
            change(&messages[index])
        }
    }
}
