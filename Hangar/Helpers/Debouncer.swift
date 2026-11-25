//
//  Debouncer.swift
//  Hangar
//

/// Runs a piece of work a moment after it was asked for, once per key. Asking again for
/// the same key before the moment is over starts the wait anew, so a burst of requests
/// ends in one run.
final class Debouncer<Key: Hashable> {
    private let delay: Duration

    /// The waits that are still running, by key.
    private var pending: [Key: Task<Void, Never>] = [:]

    init(delay: Duration) {
        self.delay = delay
    }

    /// Runs `work` after the delay, unless the key is scheduled again or cancelled first.
    func schedule(_ key: Key, _ work: @escaping () -> Void) {
        pending[key]?.cancel()

        pending[key] = Task {
            do {
                try await Task.sleep(for: delay)
            } catch {
                // Cancelled: a newer request took this one's place, or the key is gone.
                return
            }

            pending[key] = nil

            work()
        }
    }

    /// Drops what is waiting for the key, without running it.
    func cancel(_ key: Key) {
        pending.removeValue(forKey: key)?.cancel()
    }
}
