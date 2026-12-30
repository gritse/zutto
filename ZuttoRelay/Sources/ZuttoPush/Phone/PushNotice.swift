//
//  PushNotice.swift
//  Zutto
//

/// What a notification is to say of a message that was opened. The words are whoever's who
/// shows it: this library has no sentence for a person.
public nonisolated struct PushNotice: Equatable, Sendable {
    /// What it says of the tab.
    public enum Sentence: Equatable, Sendable {
        /// A program there needs the person, and in so many other tabs of the machine one
        /// does, too.
        case needsYou(others: Int)
        case failed
        case finished

        /// Something this build has no word for.
        case news

        /// The message the person asked for, to see that one arrives.
        case test
    }

    public let sentence: Sentence

    /// The tab and its workspace, where they have a name.
    public let tab: String?
    public let workspace: String?

    /// What the person calls the machine.
    public let machine: String

    /// What notifications of the same machine are gathered under: the app's id for it.
    public let thread: String

    /// Whether it may make a sound.
    public let hasSound: Bool

    init(_ content: PushContent, from machine: PushShared.Machine, hasSound: Bool) {
        sentence = switch content.kind {
        case .blocked: .needsYou(others: max(content.waiting ?? 1, 1) - 1)
        case .error: .failed
        case .done: .finished
        case .test: .test
        default: .news
        }

        tab = Self.name(content.tab)
        workspace = Self.name(content.workspaceName)
        self.machine = machine.name
        thread = machine.machine
        self.hasSound = hasSound
    }

    /// A name on one line, or `nil` when nothing is left of it.
    private static func name(_ text: String?) -> String? {
        let name = (text ?? "").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")

        return name.isEmpty ? nil : name
    }
}
