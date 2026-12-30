//
//  PushSeen.swift
//  Zutto
//

import Foundation

/// The messages a phone had lately, by their names, to tell one that comes again: whoever
/// passes messages on can read and write none, but can send one again.
///
/// ```
/// {"format":1,"ids":["AAECAwQFBgcICQoLDA0ODw"]}
/// ```
public nonisolated struct PushSeen: Codable, Equatable, Sendable {
    /// What to do with a message.
    public enum Verdict: Equatable, Sendable {
        /// It is news.
        case news

        /// It was here within the hour, as when a machine that heard no answer sent it
        /// once more: it is shown, and makes no sound.
        case again

        /// It is nothing to go by any more, and only the harmless text is shown.
        /// `wasSeen` when it was here before: then without a sound.
        case tooOld(wasSeen: Bool)
    }

    static let format = 1

    /// How many are remembered.
    static let limit = 200

    /// How old a message may be, in milliseconds: one that was here before, and any.
    static let longestAgain = 3_600_000
    static let longest = 24 * 3_600_000

    private var format = PushSeen.format

    /// The names, the last one last.
    private(set) var ids: [String] = []

    public init() {}

    /// What the file says. One that cannot be read says nothing.
    public init(reading file: Data?) {
        let read = file.flatMap { try? JSONDecoder().decode(PushSeen.self, from: $0) }

        self = read.flatMap { $0.format == Self.format ? $0 : nil } ?? PushSeen()
    }

    /// What the file is to say.
    public var bytes: Data? {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        return try? encoder.encode(self)
    }

    /// Judges a message that was opened, and remembers it.
    ///
    /// One that is too old for anybody is not remembered, as its age is enough to know it
    /// by: old messages sent again would push out the names of new ones.
    ///
    /// - Parameter now: Milliseconds since 1970, by the phone's clock.
    public mutating func take(_ content: PushContent, now: Int) -> Verdict {
        let wasSeen = ids.contains(content.id)

        guard content.at > now - Self.longest else {
            return .tooOld(wasSeen: wasSeen)
        }

        guard !wasSeen else {
            return content.at > now - Self.longestAgain ? .again : .tooOld(wasSeen: true)
        }

        ids = (ids + [content.id]).suffix(Self.limit)

        return .news
    }
}
