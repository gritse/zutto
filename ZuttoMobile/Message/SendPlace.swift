//
//  SendPlace.swift
//  Zutto
//

/// The place of Send in the field for a message, which the button of a notice takes and gives back at any moment, as
/// a connection comes or another Zutto takes the tab. A finger that is on its way to one does not mean the other.
struct SendPlace {
    private var changed: ContinuousClock.Instant?

    /// Another button is there from now on.
    mutating func change(at now: ContinuousClock.Instant = .now) {
        changed = now
    }

    /// Whether a tap is for the button that is there.
    func takesTap(at now: ContinuousClock.Instant = .now) -> Bool {
        changed.map { now - $0 >= MessageDraft.tapDelay } ?? true
    }
}
