//
//  Remedy.swift
//  ZuttoEngine
//

/// What the person can do about a trouble, for a button. It grows: keep a `default`.
public nonisolated enum Remedy: Hashable, Sendable {
    case tryAgain, openSettings, editMachine, compareHostKey, showPhoneKey
}
