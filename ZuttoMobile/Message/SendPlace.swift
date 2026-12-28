//
//  SendPlace.swift
//  Zutto
//

/// The place of Send in the field for a message, which the button of a notice takes and gives back at any moment, as
/// a connection comes or another Zutto takes the tab. A finger that is on its way to one does not mean the other.
struct SendPlace {
    /// What stands there.
    struct Look: Equatable {
        /// The notice's button, or `nil` for Send.
        let action: TerminalNotice.Action?

        /// Whether the tab takes what Send sends.
        let takesInput: Bool
    }

    private var changed: ContinuousClock.Instant?

    /// Another button is there from now on, or Send can be used from now on: that may be later than it came, as with a
    /// tab that starts slowly, and a second tap on "Start Again" would send the message then.
    mutating func change(from old: Look, to new: Look, at now: ContinuousClock.Instant = .now) {
        if new.action != old.action || (new.takesInput && !old.takesInput) {
            changed = now
        }
    }

    /// Whether a tap is for the button that is there.
    func takesTap(at now: ContinuousClock.Instant = .now) -> Bool {
        changed.map { now - $0 >= MessageDraft.tapDelay } ?? true
    }
}
