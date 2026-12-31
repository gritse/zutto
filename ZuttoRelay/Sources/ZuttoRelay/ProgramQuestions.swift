//
//  ProgramQuestions.swift
//  Zutto
//

/// What the records that wait for the person ask, so that another question is told from the one
/// before though the program says `blocked` for both: `blocked` then begins anew (`entered`).
///
/// Claude Code asks so when a second question waits behind the first, as of two agents that both
/// want to run something: the first is answered, and the next report says `blocked` again, with
/// another message and nothing between.
///
/// | The next report of a record that is `blocked` | |
/// |---|---|
/// | The same kind and message | The same question |
/// | Another kind, or another message | Another question, but the fourth in a row that comes quickly and all after it |
/// | A kind or a message where there was none, or none where there was one | The same: more or less is said of it |
///
/// **A message can change while its question stays**, as one that counts down. Its text does not
/// say which it is: a number may count, or name the next file. How often it changes does: one comes
/// quickly when the one before did not stand for `least`, and `mostQuick` in a row are taken for
/// questions that somebody answers one after the other. So a countdown is one question after its
/// first steps, and is told once. What is rewritten less often than every `least` cannot be told from
/// the next question; and neither can the next one behind a countdown, or behind more quick answers
/// than that, which is told only if the last that began was not told or seen yet.
///
/// What is asked stays here, in the memory of the process whose terminal has it anyway: only
/// that it is another question is told, and to nobody what it is.
nonisolated struct ProgramQuestions {
    /// How long a question has to stand for the next one not to come quickly, in milliseconds: as
    /// long as an agent waits before it tells a phone, by the usual rules.
    static let least = 10_000

    /// How many that come quickly are questions of their own, since one stood for so long.
    static let mostQuick = 3

    /// What a report says of one record.
    struct Report {
        let id: String
        let isBlocked: Bool
        let kind: String?
        let message: String?
    }

    private struct Question {
        var kind: String?
        var message: String?

        /// Since when it is asked in these words, or `nil` when no clock said it.
        var since: Int?

        /// How many came quickly before it, since one stood for `least`.
        var quick = 0
    }

    private var questions: [String: Question] = [:]

    /// Takes all records as they are after a report.
    ///
    /// - Parameter now: The moment, in milliseconds since 1970, or `nil` when it is not known.
    /// - Returns: The ids of the records that were blocked, and are by another question now.
    mutating func take(_ reports: [Report], at now: Int?) -> Set<String> {
        var next: [String: Question] = [:]
        var renewed: Set<String> = []

        for report in reports where report.isBlocked {
            guard var question = questions[report.id] else {
                next[report.id] = Question(kind: report.kind, message: report.message, since: now)

                continue
            }

            guard Self.differ(question.kind, report.kind) || Self.differ(question.message, report.message) else {
                question.kind = report.kind ?? question.kind
                question.message = report.message ?? question.message
                next[report.id] = question

                continue
            }

            let stood = now.flatMap { now in question.since.map { now - $0 >= Self.least } } ?? false
            let quick = stood ? 0 : question.quick + 1

            // Without a moment there is none to begin at.
            if now != nil, quick <= Self.mostQuick {
                renewed.insert(report.id)
            }

            next[report.id] = Question(kind: report.kind, message: report.message, since: now, quick: min(quick, Self.mostQuick + 1))
        }

        questions = next

        return renewed
    }

    private static func differ(_ before: String?, _ now: String?) -> Bool {
        before != nil && now != nil && before != now
    }
}
