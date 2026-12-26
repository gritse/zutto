//
//  PlayedTiming.swift
//  ZuttoEngine
//

#if DEBUG

internal import ZuttoClient

/// The time of a made-up store: the system's, plus what was skipped. A wait ends
/// when its time has come by either. So nothing stands still that a person waits
/// for, as `refresh()`, and what takes a quarter of a minute for real can be had at
/// once (`pass`).
final class PlayedTiming: RetryTiming {
    var onWake: () -> Void = {}

    /// How much time was skipped.
    private var skipped = Duration.zero

    /// The system's waits that are under way, each for the rest of a wait here.
    private var naps: [Int: Task<Void, Never>] = [:]
    private var numbered = 0

    /// How many waits were begun, which says what a store costs while nothing happens.
    private(set) var waits = 0

    /// How long each of them was to take, in the order they were begun.
    private(set) var begun: [Duration] = []

    var now: ContinuousClock.Instant {
        .now + skipped
    }

    func sleep(for wait: Duration) async throws {
        let end = now + wait

        waits += 1
        begun.append(wait)

        while now < end {
            try Task.checkCancellation()

            numbered += 1

            let number = numbered

            let nap = Task { [left = end - now] in
                _ = try? await Task.sleep(for: left)
            }

            naps[number] = nap

            await withTaskCancellationHandler {
                await nap.value
            } onCancel: {
                nap.cancel()
            }

            naps[number] = nil
        }

        try Task.checkCancellation()
    }

    /// Lets this much time pass at once: every wait that is over by then ends.
    func pass(_ time: Duration) {
        skipped += time

        // Each looks at the time again, and waits for what is left.
        for nap in naps.values {
            nap.cancel()
        }
    }
}

#endif
