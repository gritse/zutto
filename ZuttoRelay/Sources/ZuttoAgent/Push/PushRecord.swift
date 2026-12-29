//
//  PushRecord.swift
//  Zutto Agent
//

import ZuttoRelay

/// One record of a program's status as the decider keeps it: what of it stands, with when
/// each began.
///
/// `blocked` stands while the record says it. `done` and `error` stand until the program
/// works or is blocked again, or its record goes: a program may go on to `idle` by itself,
/// and what it finished is as new as before. So a record that is `idle` is looked at by
/// its times: one that has been `done` since it last worked is still news, one that was
/// stopped while it worked is not.
nonisolated struct PushRecord: Equatable, Sendable {
    /// What stands of a state.
    struct Standing: Equatable, Sendable {
        /// When it began, as the record says it.
        let began: Int

        /// When the agent heard of it first, by the same clock.
        var heard: Int
    }

    private typealias State = RelayProgramStatus.State

    let state: String

    /// When each state last began, as far as the record or the agent knows.
    private let times: [String: Int]

    var standing: [PushNeed.State: Standing]

    /// - Parameters:
    ///   - record: What the holder told.
    ///   - before: What was known of the record, or `nil` when it is new.
    ///   - isWatched: Whether the agent heard of the session before in this run: a
    ///     record that says no time and is new or in another state changed while the agent
    ///     was there, and began now. The first that is ever heard of one could be days old.
    init(_ record: CatalogProgramStatus, after before: PushRecord?, isWatched: Bool, at now: Int) {
        var times = before?.times ?? [:]

        times.merge(record.entered ?? [:]) { _, told in told }

        if record.entered?[record.state] == nil, before?.state != record.state {
            times[record.state] = isWatched ? now : nil
        }

        state = record.state
        self.times = times
        standing = [:]

        for state in Self.standing(in: record.state, times: times, after: before) {
            guard let began = times[state.rawValue] else {
                continue
            }

            let known = before?.standing[state]

            standing[state] = Standing(began: began, heard: known?.began == began ? known?.heard ?? now : now)
        }
    }

    /// Which states stand in a record that is in this state, with these times.
    private static func standing(in state: String, times: [String: Int], after before: PushRecord?) -> [PushNeed.State] {
        switch state {
        case State.blocked.rawValue:
            return [.blocked]

        case State.working.rawValue:
            return []

        default:
            break
        }

        let busy = [State.working.rawValue, State.blocked.rawValue]
        let wasBusyBetween = busy.contains { before?.times[$0] != times[$0] }
        let lastBusy = busy.compactMap { times[$0] }.max() ?? 0

        return [.error, .done].filter { outcome in
            guard let began = times[outcome.rawValue] else {
                return false
            }

            // Still what stood before, whatever the clock did meanwhile.
            let stoodBefore = before?.standing[outcome]?.began == began && !wasBusyBetween

            return outcome.rawValue == state || stoodBefore || began >= lastBusy
        }
    }
}
