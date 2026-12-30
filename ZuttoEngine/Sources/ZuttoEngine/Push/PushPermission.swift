//
//  PushPermission.swift
//  ZuttoEngine
//

/// Whether the person lets the app show notifications, as the system says it.
nonisolated enum PushPermission: Equatable, Sendable {
    case notAsked
    case allowed

    /// Only the person changes it, in the system's Settings: the system asks once.
    case denied
}
