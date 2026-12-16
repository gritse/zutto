//
//  ProcessEndLook.swift
//  Zutto
//

import Dispatch
import Synchronization

/// Watches a process for its end by looking at it, where the system has no dispatch
/// source for a process (Linux): every so often by itself, and often for a while once
/// a hint came, as when the watch connection to a holder ended, which the kernel ends
/// as the holder goes. It looks, and says the end once, on the queue it was given, by
/// a timer source there: no task waits for its turn, so a look comes when it is due
/// however busy the tasks are.
///
/// ```
/// look ── 2 s ── look ── 2 s ── look ...
///                  hint ── 20 ms looks for 2 s ── gone: ended()
/// ```
public nonisolated final class ProcessEndLook: ProcessEndWatching {
    /// How often it looks.
    public struct Pace: Sendable {
        /// By itself.
        public var usual: Duration

        /// For a while after a hint, and how long that while is.
        public var hinted: Duration
        public var hintLasts: Duration

        public init(usual: Duration = .seconds(2), hinted: Duration = .milliseconds(20), hintLasts: Duration = .seconds(2)) {
            self.usual = usual
            self.hinted = hinted
            self.hintLasts = hintLasts
        }
    }

    private struct State {
        /// What has it look, on the queue: kept here, as a source is not `Sendable`
        /// everywhere.
        var timer: (any DispatchSourceTimer)?

        /// Until when it looks often, after a hint.
        var hintedUntil: DispatchTime?
        var isOver = false
    }

    private let pace: Pace
    private let isGone: @Sendable () -> Bool
    private let ended: @Sendable () -> Void
    private let state = Mutex(State())

    /// - Parameters:
    ///   - queue: Where it looks and says the end: the main queue or the system's.
    ///   - isGone: Whether the process ended: it is gone, another has its number, or
    ///     it ended and is not waited for yet.
    ///   - ended: What is done once it ended, on the queue.
    public init(pace: Pace = Pace(), on queue: DispatchQueue, isGone: @escaping @Sendable () -> Bool, then ended: @escaping @Sendable () -> Void) {
        self.pace = pace
        self.isGone = isGone
        self.ended = ended

        let timer = DispatchSource.makeTimerSource(queue: queue)

        timer.setEventHandler { [weak self] in
            self?.look()
        }

        timer.schedule(deadline: .now(), repeating: Self.interval(pace.usual))
        state.withLock { $0.timer = timer }
        timer.resume()
    }

    deinit {
        cancel()
    }

    public func hint() {
        state.withLock { state in
            guard !state.isOver else {
                return
            }

            state.hintedUntil = .now() + Self.interval(pace.hintLasts)
            state.timer?.schedule(deadline: .now(), repeating: Self.interval(pace.hinted))
        }
    }

    public func cancel() {
        state.withLock { state in
            state.isOver = true
            state.timer?.cancel()
            state.timer = nil
        }
    }

    /// One look, on the queue: the end, said once, or the usual pace again once the
    /// while after a hint is over.
    private func look() {
        guard !state.withLock({ $0.isOver }) else {
            return
        }

        guard !isGone() else {
            cancel()
            ended()

            return
        }

        state.withLock { state in
            guard let until = state.hintedUntil, until <= .now() else {
                return
            }

            state.hintedUntil = nil
            state.timer?.schedule(deadline: .now() + Self.interval(pace.usual), repeating: Self.interval(pace.usual))
        }
    }

    private static func interval(_ duration: Duration) -> DispatchTimeInterval {
        let (seconds, attoseconds) = duration.components

        return .nanoseconds(Int(seconds) * 1_000_000_000 + Int(attoseconds / 1_000_000_000))
    }
}
