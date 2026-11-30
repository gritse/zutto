//
//  DelayedLayoutSave.swift
//  Hangar
//

/// Saves the layout a second after its last change, as Tecolot does, and while changes
/// keep coming at least every five seconds. A crash costs at most those five seconds of
/// changes to the layout.
final class DelayedLayoutSave: LayoutSaveScheduling {
    /// How long after the last change the layout is saved.
    static let delay = Duration.seconds(1)

    /// How long after the first unsaved change it is saved at the latest.
    static let longestWait = Duration.seconds(5)

    /// The one thing that waits here.
    private enum Pending {
        case save
    }

    private let debouncer: Debouncer<Pending>

    init(delay: Duration = DelayedLayoutSave.delay, longestWait: Duration = DelayedLayoutSave.longestWait) {
        debouncer = Debouncer(delay: delay, maxDelay: longestWait)
    }

    func schedule(_ save: @escaping () -> Void) {
        debouncer.schedule(.save, save)
    }

    func cancel() {
        debouncer.cancel(.save)
    }
}
