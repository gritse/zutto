//
//  FakeRetryTiming.swift
//  Hangar
//

/// Time that moves when a test says (`elapse`), the waits that are over by then
/// ending, and a wake the test plays (`wake`). A wait whose task is cancelled ends at
/// once, throwing.
final class FakeRetryTiming: RetryTiming {
    var onWake: () -> Void = {}

    private(set) var now = ContinuousClock.now

    /// Every wait asked for, in order.
    private(set) var waits: [Duration] = []

    /// A wait under way: when it is over, and what it is told then, whether it ran
    /// its course.
    private struct Sleeper {
        var until: ContinuousClock.Instant
        var continuation: CheckedContinuation<Bool, Never>
    }

    private var sleepers: [Int: Sleeper] = [:]
    private var sleeps = 0

    /// How many waits are under way.
    var waiting: Int {
        sleepers.count
    }

    func sleep(for wait: Duration) async throws {
        waits.append(wait)
        sleeps += 1

        let number = sleeps
        let until = now + wait
        let isOver = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                if Task.isCancelled {
                    continuation.resume(returning: false)
                } else {
                    sleepers[number] = Sleeper(until: until, continuation: continuation)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.end(number, isOver: false)
            }
        }

        guard isOver else {
            throw CancellationError()
        }
    }

    private func end(_ number: Int, isOver: Bool) {
        sleepers.removeValue(forKey: number)?.continuation.resume(returning: isOver)
    }

    /// Moves the time on, and ends the waits that are over by then.
    func elapse(_ time: Duration) {
        now += time

        let over = sleepers.filter { $0.value.until <= now }

        for number in over.keys.sorted() {
            end(number, isOver: true)
        }
    }

    /// Plays this Mac waking from sleep.
    func wake() {
        onWake()
    }
}
