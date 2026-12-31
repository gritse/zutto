//
//  MacFacts.swift
//  Zutto
//

import ZuttoRelay

/// What the agents were told of this Mac and of the person at it (`client`), so that each is told
/// again when something changed, and which marks of theirs this app had since when.
nonisolated struct MacFacts: Equatable, Sendable {
    /// What an app shows, as one agent is told it.
    struct Shown: Equatable, Sendable {
        /// Whether the window is the one the person works in.
        var isInFront: Bool

        /// The sessions of that agent's machine that can be read in the window.
        var visible: [String]

        /// Whether the person left something of it for another: the window, or a tab.
        func isLeft(for other: Shown) -> Bool {
            isInFront && !other.isInFront || !Set(visible).isSubset(of: other.visible)
        }
    }

    /// What one agent was told last, and when, on the connection there is.
    struct Said: Equatable, Sendable {
        var at: Duration
        var areScreensDark: Bool
        var shown: Shown

        /// What this app had heard by then, and by the last input.
        var heard: CatalogClient.Heard

        /// Whether something that was shown was left since, and what is to be said of that was said.
        var isLeftBehind = false
    }

    /// How long a change of what can be read waits after the last word: who goes through their
    /// tabs is not told of at each.
    static let pause = Duration.seconds(1)

    var said: [CatalogMachine: Said] = [:]
    var marks: [CatalogMachine: HeardMarks] = [:]

    /// The agents that do not know the word, on the connection there is.
    var refused: Set<CatalogMachine> = []

    /// Whether this Mac is looked at, and whether a look was asked for that is not there yet: at
    /// once, or a moment later.
    var isWatched = false
    var isLookAsked = false
    var isLookAskedForLater = false

    /// Whether nobody touched this Mac since it slept: the agents are told nothing until then,
    /// and go on taking the app for gone.
    var isUntouched = false

    /// The machines whose agents are told that the app quits and did not answer yet: it quits
    /// once there is none.
    var saysGoodbyeTo: Set<CatalogMachine> = []
}

nonisolated extension CatalogClient {
    /// What this app says of itself and this Mac.
    ///
    /// - Parameters:
    ///   - heard: The last marks it had from that agent, now and when the last input was made.
    init(
        _ look: PresenceLook,
        lastInput: Duration,
        shown: MacFacts.Shown,
        heard: Heard,
        app: String,
        away: String? = nil
    ) {
        // A whole second more rather than less: what finished in it was perhaps not seen.
        let idle = Int(((look.at - lastInput) / .seconds(1)).rounded(.up))

        self.init(
            app: app,
            kind: Self.mac,
            facts: [
                Self.idle: .secondsAgo(min(max(idle, Self.secondsAgo.lowerBound), Self.secondsAgo.upperBound)),
                Self.front: .flag(shown.isInFront),
                Self.dark: .flag(look.areScreensDark),
            ],
            visible: Array(shown.visible.prefix(Self.mostVisible)),
            heard: heard,
            away: away
        )
    }
}
