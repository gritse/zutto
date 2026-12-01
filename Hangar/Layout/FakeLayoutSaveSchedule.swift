//
//  FakeLayoutSaveSchedule.swift
//  Hangar
//

/// Stands in for the delayed save in previews and tests, where no time passes. It saves
/// the moment it is asked, unless a test holds the saves back to let the wait end itself.
final class FakeLayoutSaveSchedule: LayoutSaveScheduling {
    /// Whether a save waits for `fire()` and does not run at once.
    var holdsSaves = false

    /// How many times a save was asked for.
    private(set) var scheduleCount = 0

    /// How many times the waiting save was dropped.
    private(set) var cancelCount = 0

    private var pending: (() -> Void)?

    /// Whether a save is waiting.
    var isPending: Bool {
        pending != nil
    }

    func schedule(_ save: @escaping () -> Void) {
        scheduleCount += 1

        guard holdsSaves else {
            save()

            return
        }

        pending = save
    }

    func cancel() {
        cancelCount += 1
        pending = nil
    }

    /// Lets the wait end: the save that is waiting runs. Without one, nothing happens.
    func fire() {
        let save = pending

        pending = nil
        save?()
    }
}
