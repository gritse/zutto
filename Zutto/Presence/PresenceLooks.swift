//
//  PresenceLooks.swift
//  Zutto
//

/// Decides from one look at the system after another when the last input at this Mac was, and
/// when it is time to tell the agents again. It is a value, and asks nothing itself. Whether
/// somebody counts as being there is no matter of this app: an agent decides that, by the rules
/// of each phone.
///
/// | What a look finds | What follows |
/// |---|---|
/// | An input, and the one the agents know was 20 seconds ago or more | They are told |
/// | Nothing new, and they were told a minute ago | They are told again, until the last input is an hour ago or the screens are dark |
/// | The Mac is about to sleep (`leave`), or slept since the look before | When the last input was is not known any more, and nothing is told, until somebody touches the Mac |
/// | A touch before the Mac sleeps, as of who chose Sleep and lets go of the mouse | Nothing, for half a minute: they said that they go |
///
/// **An input** is new when it was after the last one. The system says when it was in steps of
/// half a second, rounded down, and up to half a second late (macOS 27.2). So one can be found
/// only by the look after next, with a time before the look in between: it is no matter how long
/// ago that look was.
///
/// **A sleep.** Whether the system counts the time asleep in the time since the last input is
/// written nowhere. So that time is never believed over a sleep: an input counts from there on
/// only when it was after the look that found the sleep, by a clock that stands still in one. Without
/// that, a Mac that wakes at night by itself could tell an agent that somebody is there.
nonisolated struct PresenceLooks: Equatable, Sendable {
    /// How often it is looked at.
    static let step = Duration.seconds(5)

    /// How old what the agents know of the last input gets while somebody types.
    static let news = Duration.seconds(20)

    /// How often they are told again though nothing is new, and until when after the last input:
    /// as long as a rule can ask for (`CatalogPushRules`). It is less than half of what an agent
    /// waits before it takes an app for silent.
    static let again = Duration.seconds(60)
    static let longest = Duration.seconds(3_600)

    /// Until when after the last input the looks have to be on time.
    static let onTime = Duration.seconds(600)

    /// Until when they go on with the screens dark: whoever comes back lights them up.
    static let dark = Duration.seconds(120)

    /// How long the Mac has to have slept for it to count.
    static let shortestSleep = Duration.seconds(5)

    /// How long after its word that it goes to sleep a Mac is waited for to do so.
    static let fallsAsleep = Duration.seconds(30)

    /// By how much two readings can differ in when the same input was.
    private static let jitter = Duration.milliseconds(100)

    private struct Told: Equatable, Sendable {
        let at: Duration
        let lastInput: Duration
    }

    private var before: PresenceReading?
    private var lastInput: Duration?

    /// When the Mac was last about to sleep, or found to have slept: no input before it counts.
    private var slept: Duration?

    /// When the Mac said that it goes to sleep, until it did.
    private var goesToSleep: Duration?

    /// What the agents were told last.
    private var told: Told?

    /// Takes a look.
    mutating func take(_ reading: PresenceReading, areScreensDark: Bool = false) -> PresenceLook {
        var look = PresenceLook(at: reading.awake, areScreensDark: areScreensDark)

        defer {
            before = reading
        }

        if let before, reading.asleep - before.asleep >= Self.shortestSleep {
            goesToSleep = nil
            forget(at: reading.awake)

            return look
        }

        if let goesToSleep {
            guard reading.awake - goesToSleep >= Self.fallsAsleep else {
                slept = reading.awake

                return look
            }

            self.goesToSleep = nil
        }

        let input = reading.awake - reading.sinceInput

        if let known = lastInput ?? slept {
            if input > known + Self.jitter {
                lastInput = input
            }
        } else {
            // The first look has nothing before it.
            lastInput = input
        }

        guard let lastInput else {
            return look
        }

        look.lastInput = lastInput
        look.isForAll = isTimeToTell(at: look.at, lastInput: lastInput, areScreensDark: areScreensDark)

        if look.isForAll {
            told = Told(at: look.at, lastInput: lastInput)
        }

        return look
    }

    /// The Mac is about to sleep: a last look, and then only what the person touches from here on
    /// counts.
    mutating func leave(_ reading: PresenceReading, areScreensDark: Bool = false) -> PresenceLook {
        let look = take(reading, areScreensDark: areScreensDark)

        goesToSleep = reading.awake
        forget(at: reading.awake)

        return look
    }

    /// The Mac woke, however short it slept.
    mutating func wake() {
        goesToSleep = nil
    }

    /// There are agents that were told nothing yet: the next look is for them.
    mutating func tellAgain() {
        told = nil
    }

    /// Whether it is to be looked at again after a look, by itself.
    static func goOn(after look: PresenceLook) -> Bool {
        !look.areScreensDark || look.lastInput.map { look.at - $0 < dark } ?? false
    }

    /// Whether the looks after this one have to be on time.
    static func areOnTime(after look: PresenceLook) -> Bool {
        look.lastInput.map { look.at - $0 < onTime } ?? false
    }

    private mutating func forget(at moment: Duration) {
        lastInput = nil
        told = nil
        slept = moment
    }

    private func isTimeToTell(at now: Duration, lastInput: Duration, areScreensDark: Bool) -> Bool {
        guard let told else {
            return true
        }

        if lastInput > told.lastInput, now - told.lastInput >= Self.news {
            return true
        }

        return !areScreensDark && now - told.at >= Self.again && now - lastInput < Self.longest
    }
}
