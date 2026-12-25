//
//  LinkRiders.swift
//  ZuttoEngine
//

internal import Synchronization

/// The programs that ride one link. A program rides from when it was run until it
/// said how it ended; one that was closed here, or that nobody holds any more, is
/// waited for that long too, within a limit: a program whose last words may still be
/// on their way is waited for when the app is left.
///
/// It is asked from any thread, as a program is closed and let go of on any: so what
/// a program did a moment before the app is left counts, without a turn of the main
/// actor between.
nonisolated final class LinkRiders: Sendable {
    private struct Rider: Sendable {
        /// The program, held only as long as somebody else holds it.
        weak var program: PhoneProgram?

        /// What waits for its last words to arrive, once it was closed or let go of.
        var settling: Task<Void, Never>?
    }

    private struct Kept: Sendable {
        var riders: [Int: Rider] = [:]
        var numbered = 0

        /// Whether the app was left, and whether since then a program that was
        /// closed here rode no more without the machine's word that it is over.
        var isLeft = false
        var isUnheard = false
    }

    private let kept = Mutex(Kept())

    /// Whether a program rides the link.
    var isRidden: Bool {
        kept.withLock { !$0.riders.isEmpty }
    }

    /// The number of the next program, under which it rides.
    func number() -> Int {
        kept.withLock { kept in
            kept.numbered += 1

            return kept.numbered
        }
    }

    func rides(_ program: PhoneProgram, as number: Int) {
        kept.withLock { $0.riders[number] = Rider(program: program) }
    }

    /// The program was closed or let go of, and rides until the machine said how it
    /// ended, which the task waits for. A program that rides no more is not put back.
    func settles(_ number: Int, in task: Task<Void, Never>) {
        kept.withLock { kept in
            if kept.riders[number] != nil {
                kept.riders[number]?.settling = task
            }
        }
    }

    /// The program rides no more.
    ///
    /// - Parameter isHeard: Whether the machine said that the program is over, for
    ///   one that was closed here: such a program reads nothing more. Of one that
    ///   ran out of its time nothing is known, and it may still be handed what it
    ///   was sent.
    func done(_ number: Int, isHeard: Bool = true) {
        kept.withLock { kept in
            if kept.riders.removeValue(forKey: number) != nil, kept.isLeft, !isHeard {
                kept.isUnheard = true
            }
        }
    }

    /// The app was left, and the link is about to be closed: from now on it counts
    /// whether the machine says of each program that was closed here that it is over.
    func left() {
        kept.withLock { $0.isLeft = true }
    }

    /// Returns once nothing that the programs were sent waits to leave this side,
    /// and those that were closed said how they ended or ran out of their time.
    ///
    /// - Returns: Whether the machine said of every program that was closed here and
    ///   still rode when the app was left that it is over, so that none of them
    ///   reads later what it was sent.
    func whenSent() async -> Bool {
        let (programs, settling) = kept.withLock { kept in
            (kept.riders.values.compactMap(\.program), kept.riders.values.compactMap(\.settling))
        }

        for program in programs {
            await program.drained()
        }

        for task in settling {
            await task.value
        }

        return kept.withLock { !$0.isUnheard }
    }
}
