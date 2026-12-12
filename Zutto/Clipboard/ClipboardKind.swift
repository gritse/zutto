//
//  ClipboardKind.swift
//  Zutto
//

/// What a program asks to do with the clipboard. A tab is allowed each on its own:
/// allowing reads allows no writes.
nonisolated enum ClipboardKind: Hashable, Sendable {
    case read
    case write
}
