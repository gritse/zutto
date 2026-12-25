//
//  TabTimes.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// How long the open tab waits, and how often it tries: the phone's own.
nonisolated struct TabTimes: Equatable, Sendable {
    /// How long a tab waits before it attaches again.
    var reattach = Duration.milliseconds(250)

    /// After how long an attach without a picture is slow.
    var slow = Duration.seconds(15)

    /// How long a session has to say `hello` once the program that reaches it runs.
    var hello = Duration.seconds(15)

    /// How long the machine has to say how the program of a closed attach ended.
    var ending = Duration.seconds(2)

    /// How often a tab tries again. A holder that does not listen yet is asked
    /// again at once, for five seconds in all. A session that is there and says
    /// nothing takes all of `hello` each time, so the second try without an answer is
    /// the last: half a minute, where the Mac's twenty would be five.
    static let tries = SessionAttachmentTries(notListening: 20, withoutAnswer: 1)
}
