//
//  Kept.swift
//  ZuttoEngine
//

/// What reading something that is kept gave. "Cannot be read now" is not "not there":
/// only what is missing is begun anew.
nonisolated enum Kept<Value: Equatable & Sendable>: Equatable, Sendable {
    case found(Value)
    case missing

    /// It is there, or may be, and was not handed out now: a keychain that is closed
    /// while the phone is locked, a file the system does not let be read.
    case closed

    /// It is there and is nothing this app can use: of a newer app's format, or broken.
    case unreadable(isFromANewerApp: Bool)

    /// What was found, if anything was.
    var found: Value? {
        if case .found(let value) = self {
            return value
        }

        return nil
    }
}
