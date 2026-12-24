//
//  NewKey.swift
//  ZuttoEngine
//

internal import Foundation

/// What came of making a key.
nonisolated enum NewKey: Equatable, Sendable {
    /// A new key, as it is kept.
    case made(kind: KeptKey.Kind, key: Data)

    /// None could be made now, as on a phone that is locked: later one may be.
    case notNow

    /// This device makes no key at all.
    case never
}
