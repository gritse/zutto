//
//  SeenOutcome.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// The outcome of a program that the person saw in its tab's terminal: what the
/// program finished at or failed with, and when that began, as its machine said it.
/// A program that says the same again later, as one that worked on and finished
/// anew while the app was away, began it at another moment, and is news.
///
/// A machine that says no times says the same outcome with no moment each time:
/// there a second outcome of the same kind that came while nobody heard cannot be
/// told from the first, and stays seen.
nonisolated struct SeenOutcome: Equatable, Sendable {
    let activity: ProgramActivity

    /// When the program's own record entered the state it is in, in milliseconds
    /// since 1970 by its machine's clock, or `nil` where the machine said none.
    let entered: Int?

    /// The outcome a session's records say now, when it is one that ends once it
    /// was seen: finished, or failed. `nil` for anything else.
    init?(_ records: [CatalogProgramStatus]) {
        let records = ListShown.bounded(records)

        guard let activity = ProgramStatus(records)?.activity, Attention(activity)?.endsWhenSeen == true else {
            return nil
        }

        self.activity = activity

        // The program's own record is the first without an id, as the status reads it.
        let own = records.first { $0.id.isEmpty && RelayProgramStatus.State(rawValue: $0.state) != nil }

        entered = own.flatMap { $0.entered?[$0.state] }
    }
}
