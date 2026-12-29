//
//  PushKind.swift
//  Zutto
//

/// What a message to a phone tells: the state a program went into, by its name, or that the
/// person tries the way. A word this build does not know, as a newer agent may send one, is
/// kept as it is, and a phone says that there is news.
public nonisolated struct PushKind: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A program needs an answer or a permission.
    public static let blocked = PushKind(rawValue: "blocked")

    /// A program failed.
    public static let error = PushKind(rawValue: "error")

    /// A program finished.
    public static let done = PushKind(rawValue: "done")

    /// The person asked for a message, to see that one arrives.
    public static let test = PushKind(rawValue: "test")
}
