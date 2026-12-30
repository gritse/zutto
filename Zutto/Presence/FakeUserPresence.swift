//
//  FakeUserPresence.swift
//  Zutto
//

/// Somebody at a Mac, or nobody, as a test plays it. Nobody is there until it says so, and
/// time stands still until it moves it.
final class FakeUserPresence: UserPresence {
    /// A wait under way: how much of it is left, and what it is told when it ends, whether it
    /// ran its course.
    private struct Waiter {
        var left: Duration
        let ended: CheckedContinuation<Bool, Never>
    }

    private var reading = PresenceReading(sinceInput: .seconds(86_400), awake: .zero, asleep: .zero)
    private var waiters: [Int: Waiter] = [:]

    /// Whether the time asleep is in the time since the last input. Both have to do.
    var countsSleepInSinceInput = false

    var onEvent: (PresenceEvent) -> Void = { _ in }

    var isOnTime = false

    /// Every wait that was asked for, in order.
    private(set) var waits: [Duration] = []

    /// How many are under way.
    var waiting: Int {
        waiters.count
    }

    func read() -> PresenceReading {
        reading
    }

    func wait(for time: Duration) async throws {
        waits.append(time)

        let number = waits.count
        let isOver = await withTaskCancellationHandler {
            await withCheckedContinuation { ended in
                if Task.isCancelled {
                    ended.resume(returning: false)
                } else {
                    waiters[number] = Waiter(left: time, ended: ended)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.waiters.removeValue(forKey: number)?.ended.resume(returning: false)
            }
        }

        guard isOver else {
            throw CancellationError()
        }
    }

    /// The person touches the Mac now.
    func touch() {
        reading.sinceInput = .zero
    }

    /// Time goes by with nobody touching it.
    func elapse(_ time: Duration) {
        reading.awake += time
        reading.sinceInput += time
        endWaits(after: time)
    }

    /// The Mac sleeps for so long, and wakes: the system says so, and whatever waited for less
    /// is over.
    func sleep(_ time: Duration) {
        reading.asleep += time

        if countsSleepInSinceInput {
            reading.sinceInput += time
        }

        onEvent(.woke)
        endWaits(after: time)
    }

    private func endWaits(after time: Duration) {
        for number in waiters.keys.sorted() {
            waiters[number]?.left -= time

            if let waiter = waiters[number], waiter.left <= .zero {
                waiters[number] = nil
                waiter.ended.resume(returning: true)
            }
        }
    }
}
