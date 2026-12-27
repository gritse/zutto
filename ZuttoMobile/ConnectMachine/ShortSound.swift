//
//  ShortSound.swift
//  Zutto
//

import Foundation
import Synchronization

/// A sound for a moment, which nobody waits for. Preparing and starting one takes the
/// phone's audio hardware, and the system lets the caller wait until it has it, for good when
/// the audio does not answer.
///
/// So all of it is on a thread of its own, and neither on the main one nor on one of the few
/// that the app's tasks share. A sound that is not ready within its time is not heard any
/// more, and while one still hangs, none is begun beside it. The player of the one before is
/// let go of there as well.
final class ShortSound {
    private let limit: Duration
    private let make: @Sendable () -> (any SoundPlaying)?

    private(set) var isUnderWay = false

    /// Kept while it plays: a player that goes falls silent.
    private var last: (any SoundPlaying)?

    /// - Parameters:
    ///   - limit: How long after `play` it may still begin: headphones without a wire can take
    ///     a second or two.
    ///   - make: Makes the player, on the sound's thread.
    init(limit: Duration = .seconds(3), make: @escaping @Sendable () -> (any SoundPlaying)?) {
        self.limit = limit
        self.make = make
    }

    /// Returns at once.
    func play() {
        guard !isUnderWay else {
            return
        }

        isUnderWay = true

        let end = ContinuousClock.now + limit
        let old = Mutex(last)

        last = nil

        let thread = Thread { [make, weak self] in
            old.withLock { $0 = nil }

            let player = Self.start(make, before: end)

            Task { @MainActor in
                self?.last = player
                self?.isUnderWay = false
            }
        }

        thread.name = "Zutto sound"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// - Returns: What plays now; `nil` when nothing does.
    private nonisolated static func start(_ make: () -> (any SoundPlaying)?, before end: ContinuousClock.Instant) -> (any SoundPlaying)? {
        guard let player = make(), player.prepare(), ContinuousClock.now < end, player.start() else {
            return nil
        }

        // Starting it took too long as well.
        guard ContinuousClock.now < end else {
            player.stop()

            return nil
        }

        return player
    }
}
