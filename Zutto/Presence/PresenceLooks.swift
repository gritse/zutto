//
//  PresenceLooks.swift
//  Zutto
//

/// Decides from one look at the system after another whether somebody is at the Mac: while
/// there was input in the last two minutes. It is a value, and asks nothing itself.
///
/// | What a look finds | What follows |
/// |---|---|
/// | Input within two minutes | Somebody is there; looked at again after a minute, or when the two are over |
/// | None | Nobody is; looked at again after some seconds, so that who comes back is seen soon |
/// | The Mac is about to sleep (`leave`) | Nobody is: the lid was closed, or nobody was there for long |
/// | The Mac slept since the look before | It is not known: what was before the sleep says nothing of who woke it. Input from here on says that somebody is there, some seconds without any that nobody is |
///
/// **A sleep.** Whether the system counts the time asleep in the time since the last input is
/// written nowhere. So that time alone is never believed over a sleep: input is new only when
/// it is more recent than the look before, by a clock that stands still while the Mac sleeps,
/// and a look that finds a sleep takes none for new. Without that, a Mac that wakes at night by
/// itself could tell another machine's agent that somebody is there.
nonisolated struct PresenceLooks: Equatable, Sendable {
    /// For how long after the last input somebody counts as being there.
    static let stay = Duration.seconds(120)

    /// How often it is looked at while somebody is there: often enough that what an agent was
    /// told (`MachineCatalog.presence`) never runs out between.
    static let step = Duration.seconds(60)

    /// And while nobody is.
    static let stepAway = Duration.seconds(5)

    /// How long the Mac has to have slept for it to count.
    static let shortestSleep = Duration.seconds(5)

    /// What a look came to.
    struct Finding: Equatable, Sendable {
        /// Whether somebody is there, or `nil` when that is not known yet.
        let isSomebodyThere: Bool?

        /// How long ago the last input was, or `nil` when that is not known, as after a sleep.
        let sinceInput: Duration?

        /// When to look again.
        let next: Duration
    }

    private var before: PresenceReading?

    /// When the last input was, and when a sleep was found that no input followed yet, by the
    /// clock that stands still in a sleep.
    private var lastInput: Duration?
    private var wokeAt: Duration?

    /// Whether the person left since, as the Mac was about to sleep.
    private var hasLeft = false

    /// The person leaves, as the Mac is about to sleep: only what they touch from here on says
    /// that somebody is there.
    mutating func leave(_ reading: PresenceReading) {
        _ = take(reading)
        hasLeft = true
    }

    /// Takes a look.
    mutating func take(_ reading: PresenceReading) -> Finding {
        defer {
            before = reading
        }

        if let before, reading.asleep - before.asleep >= Self.shortestSleep {
            lastInput = nil
            wokeAt = reading.awake

            return Finding(isSomebodyThere: nil, sinceInput: nil, next: Self.stepAway)
        }

        // The first look has nothing before it, and whoever started the app is there.
        if before.map({ reading.sinceInput < reading.awake - $0.awake }) ?? true {
            lastInput = reading.awake - reading.sinceInput
            wokeAt = nil
            hasLeft = false
        }

        let sinceInput = lastInput.map { reading.awake - $0 }

        if !hasLeft, let left = lastInput.map({ $0 + Self.stay - reading.awake }), left > .zero {
            return Finding(isSomebodyThere: true, sinceInput: sinceInput, next: min(left, Self.step))
        }

        if let left = wokeAt.map({ $0 + Self.stepAway - reading.awake }), left > .zero {
            return Finding(isSomebodyThere: nil, sinceInput: nil, next: left)
        }

        return Finding(isSomebodyThere: false, sinceInput: sinceInput, next: Self.stepAway)
    }
}
