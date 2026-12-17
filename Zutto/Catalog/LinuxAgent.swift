//
//  LinuxAgent.swift
//  Zutto
//

/// What this Zutto needs of a Linux machine's agent, `zutto-session` there: a build
/// number (Zutto Agent's, which the program is built with and says in its answer to
/// `hello`) of at least `least`. One below it is too old, which the machine's header
/// says with the release to take the current one from (`CatalogTrouble.tooOld`).
///
/// The protocol's versions (`CatalogVersion`) say what the two speak; this says what
/// the agent does beside it, which a Zutto relies on. It is raised rarely, as the
/// protocol's least version is: only for what a Zutto cannot do without, and with a
/// release's notice. A newer agent serves this Zutto as long as the protocol's
/// versions have one in common.
nonisolated enum LinuxAgent {
    /// The least build number: the first agent started by a connection, which ends
    /// the sessions of the model before it once (Zutto 0.1.3).
    static let least = 5

    /// Whether the agent that said this is older than this Zutto needs. One that
    /// says no number cannot be told, and is taken as it is.
    static func isTooOld(_ greeting: AgentGreeting) -> Bool {
        guard let number = greeting.agent else {
            return false
        }

        return number < least
    }
}
