//
//  PhoneKey.swift
//  ZuttoEngine
//

/// This phone's key.
public nonisolated enum PhoneKey: Hashable, Sendable {
    /// It is being made, or the phone does not hand it out now, as while it is locked.
    case making

    /// The whole line for `authorized_keys`.
    case ready(line: String)

    /// Offer `makeNewPhoneKey()`, after a question.
    case unusable
}
