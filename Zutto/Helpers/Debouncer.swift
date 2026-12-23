//
//  Debouncer.swift
//  Zutto
//

/// Runs a piece of work a moment after it was asked for, once per key. Asking again for
/// the same key before the moment is over starts the wait anew, so a burst of requests
/// ends in one run.
///
/// With a longest wait, a burst that does not end still gets its run: the work runs no
/// later than that long after the first request that has not run yet.
final class Debouncer<Key: Hashable> {
    private let delay: Duration
    private let maxDelay: Duration?

    /// A wait that is still running, with the number of the request it is for.
    private struct Wait {
        var request: UInt64
        var task: Task<Void, Never>
    }

    /// The waits that are still running, by key.
    private var pending: [Key: Wait] = [:]

    /// How many requests were made, which numbers each: a wait whose sleep ended goes
    /// on only when the key's wait is still its own, and takes only its own away.
    private var requests: UInt64 = 0

    /// When the first request that has not run yet was made, by key.
    private var firstRequest: [Key: ContinuousClock.Instant] = [:]

    /// How many waits have not come to their end yet: neither run their work nor
    /// found that they were cancelled.
    private var waitsUnderWay = 0

    /// - Parameters:
    ///   - delay: How long after the last request the work runs.
    ///   - maxDelay: How long after the first request it runs at the latest, however
    ///     many requests follow. Without one, requests can push the run back for ever.
    init(delay: Duration, maxDelay: Duration? = nil) {
        self.delay = delay
        self.maxDelay = maxDelay
    }

    /// Runs `work` after the delay, unless the key is scheduled again or cancelled first.
    /// Scheduled again, the newer work takes its place.
    func schedule(_ key: Key, _ work: @escaping () -> Void) {
        pending[key]?.task.cancel()

        let wait = wait(for: key)

        requests += 1
        waitsUnderWay += 1

        let request = requests

        let task = Task {
            defer {
                waitsUnderWay -= 1
            }

            do {
                try await Task.sleep(for: wait)
            } catch {
                // Cancelled: a newer request took this one's place, or the key is gone.
                return
            }

            // A cancel or a newer request may have come after the sleep ended and
            // before this went on: the sleep does not throw then, and the key's wait,
            // if it has one, is the newer request's.
            guard !Task.isCancelled, pending[key]?.request == request else {
                return
            }

            pending[key] = nil
            firstRequest[key] = nil

            work()
        }

        pending[key] = Wait(request: request, task: task)
    }

    /// Whether nothing is on its way, for any key: every wait has run its work or
    /// has itself found that it was cancelled. A wait that was cancelled and has not
    /// come to that yet still counts, so that whoever waits for this knows that
    /// nothing can run any more.
    var isIdle: Bool {
        waitsUnderWay == 0
    }

    /// Whether work for the key is waiting to run.
    func isScheduled(_ key: Key) -> Bool {
        pending[key] != nil
    }

    /// Drops what is waiting for the key, without running it.
    func cancel(_ key: Key) {
        pending.removeValue(forKey: key)?.task.cancel()
        firstRequest[key] = nil
    }

    /// How long a request made now waits: the delay, cut short where the longest wait
    /// since the first request ends sooner.
    private func wait(for key: Key) -> Duration {
        guard let maxDelay else {
            return delay
        }

        let now = ContinuousClock.now
        let first = firstRequest[key, default: now]

        firstRequest[key] = first

        return min(delay, max(.zero, maxDelay - (now - first)))
    }
}
