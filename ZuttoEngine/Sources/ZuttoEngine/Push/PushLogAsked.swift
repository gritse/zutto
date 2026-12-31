//
//  PushLogAsked.swift
//  ZuttoEngine
//

/// A machine's log that the person wants to read.
nonisolated struct PushLogAsked: Equatable, Sendable {
    var log: NotificationLog

    /// Whether the machine was asked for it.
    var isSent = false
}
