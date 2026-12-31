//
//  NotificationLog.swift
//  ZuttoEngine
//

/// What a machine wrote down of why phones were told, or were not (`ZuttoStore.loadNotificationLog(from:)`).
public nonisolated struct NotificationLog: Equatable, Sendable {
    public enum State: Hashable, Sendable {
        case loading
        case loaded
        case failed(Problem)
    }

    public enum Problem: Hashable, Sendable {
        /// The machine is not connected, or went before it answered.
        case notConnected

        /// It was asked twice, and went each time before it answered.
        case noAnswer

        /// Zutto there writes nothing down yet: it needs an update.
        case tooOld

        /// It did not hand it out, with its own words.
        case refused(said: String)
    }

    public var state: State

    /// The last lines, the newest last, in the machine's own words; those that were loaded before stay while it is loaded
    /// again. They name no tab and no machine but by the first eight letters of their ids.
    public var lines: [String]

    public init(state: State, lines: [String] = []) {
        self.state = state
        self.lines = lines
    }

    /// How many lines are asked for.
    static let length = 200
}
