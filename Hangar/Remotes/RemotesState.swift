//
//  RemotesState.swift
//  Hangar
//

/// What the window knows of the remote machines the person listed.
nonisolated struct RemotesState: Equatable, Sendable {
    /// Every machine that was read, in the order the list has them, with those the
    /// person switched off.
    var machines: [RemoteMachine] = []

    /// Why the list could not be read the last time it was, in words, or `nil` when it
    /// was read. The machines are then those read before.
    var failure: String?

    /// The machines that are shown and can be worked on: all but those the person
    /// switched off. This is the one place that decides what switching a machine off does.
    var shownMachines: [RemoteMachine] {
        machines.filter(\.isEnabled)
    }
}
