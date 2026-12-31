//
//  RelayProgramStatus+Entered.swift
//  Zutto
//

// When each state of a record began (`entered`): how the times are taken, and how
// they are written by the states' names.
//
// The times say facts, and whoever reads them decides what they mean. No state counts
// for more than another here: a record that was `working`, then `done`, then `idle`
// has the three times, and one that goes back to a state has the time it last went
// there. One that is `blocked` by another question than before went there again. Nothing
// is kept of a record that went away: one that comes back begins anew.
//
// A record is the one with its `id`, whatever `app` it names: a program that leaves
// its name out of a report is the same program.
//
// The function is called for every report, one after the other, where a session's
// terminal reads them (`RelayScreenHost`): several can come in one read, of which only
// the last list is told, and each state a record went into on the way has its time.

package nonisolated extension Array where Element == RelayProgramStatus {
    /// The records with their times, after the records that were there before, in the
    /// order they have now.
    ///
    /// - A record that brings its own times keeps them as they are.
    /// - One whose state is the one it had before has the times it had before, but for one that
    ///   is `renewed`: that state begins anew.
    /// - One whose state is another, or that was not there before, has the times it
    ///   had before, if any, and `now` as the time of its state.
    ///
    /// - Parameter renewed: The ids of the records that came into the state they had once more
    ///   (`ProgramQuestions`), which only who reads the reports themselves can know.
    /// - Parameter now: The moment, in milliseconds since 1970, or `nil` when it is
    ///   not known: the state that began then has no time, and not the one of an
    ///   earlier time the record was in it, which would be a wrong one.
    func timed(after before: [RelayProgramStatus], renewed: Set<String> = [], now: Int?) -> [RelayProgramStatus] {
        let earlier = Dictionary(before.map { ($0.id, $0) }) { _, later in later }

        return map { record in
            guard record.entered.isEmpty else {
                return record
            }

            let was = earlier[record.id]
            var timed = record

            timed.entered = was?.entered ?? [:]

            if was?.state != record.state || renewed.contains(record.id) {
                timed.entered[record.state] = now
            }

            return timed
        }
    }
}

package nonisolated extension RelayProgramStatus {
    /// The times by the names of their states, as a message says them, or `nil` when
    /// there is none: the field is left out then.
    var enteredByName: [String: Int]? {
        guard !entered.isEmpty else {
            return nil
        }

        return Dictionary(uniqueKeysWithValues: entered.map { ($0.key.rawValue, $0.value) })
    }

    /// The record as a window is told it and as the terminal read it, without a time.
    var withoutTimes: RelayProgramStatus {
        RelayProgramStatus(id: id, state: state, app: app)
    }
}

nonisolated extension RelayProgramStatus {
    /// What is taken of the times a message says: those of the states this build
    /// knows, and only a time after 1970.
    static func entered(named times: [String: Int]?) -> [State: Int] {
        var entered: [State: Int] = [:]

        for (name, time) in times ?? [:] where time > 0 {
            if let state = State(rawValue: name) {
                entered[state] = time
            }
        }

        return entered
    }
}
