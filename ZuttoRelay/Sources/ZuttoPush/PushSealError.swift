//
//  PushSealError.swift
//  Zutto
//

/// Why a message could not be sealed or opened. It says nothing of a key or a content.
public nonisolated enum PushSealError: Error, Equatable, Sendable {
    /// The content has more bytes than a message holds.
    case contentTooLong

    /// The body is of a format this build does not know.
    case unknownFormat(UInt8)

    /// The body does not open with these keys, or is damaged.
    case notForThisPhone

    /// The bytes are no public key of the curve, or no private one.
    case badKey

    /// The content is no message, or has a `v` this build does not know.
    case unreadable
}
