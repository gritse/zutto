//
//  PushLogAsked.swift
//  ZuttoEngine
//

/// A machine's log that the person wants to read.
nonisolated struct PushLogAsked: Equatable, Sendable {
    var log: NotificationLog

    /// Whether they still have it before them: a machine is asked by itself only then.
    var isShown = true

    /// How often the machine was asked for it since they last wanted it.
    var times = 0

    /// It is asked once more when it went before it answered, and then no more: what ended its
    /// connection may be the question.
    static let most = 2
}
