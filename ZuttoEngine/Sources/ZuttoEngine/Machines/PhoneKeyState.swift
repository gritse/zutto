//
//  PhoneKeyState.swift
//  ZuttoEngine
//

/// Where the engine is with this phone's key.
nonisolated enum PhoneKeyState: Equatable, Sendable {
    /// Not read yet, or the keychain did not hand it out: it is asked again when the
    /// app is in front. No key is made meanwhile, as one may be there.
    case awaited

    /// The keychain has none, and one is being made.
    case making

    /// The whole line for `authorized_keys`, with its comment.
    case ready(line: String)

    /// What is kept is no key this phone can use, or none could be made or kept.
    case unusable
}
