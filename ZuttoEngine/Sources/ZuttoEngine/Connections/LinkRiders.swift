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
/// It also remembers that the link is in doubt: a program that was closed here rode
/// no more without the machine's word that it is over, so what it was sent may
/// still be on its way, or the link was being proven when the app was left. It is so
/// until the link proves itself, or the machine says of another closed program
/// that it is over, which is its word too. A link in doubt is never closed in order.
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

        var isInDoubt = false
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
    /// - Parameter isHeard: For one that was closed here, whether the machine said
    ///   that the program is over: such a program reads nothing more, and the link
    ///   answered. Of one that ran out of its time nothing is known, and the link is
    ///   in doubt. `nil` for a program that was not closed here.
    func done(_ number: Int, isHeard: Bool? = nil) {
        kept.withLock { kept in
            guard kept.riders.removeValue(forKey: number) != nil, let isHeard else {
                return
            }

            kept.isInDoubt = !isHeard
        }
    }

    /// Whether the link is in doubt.
    var isInDoubt: Bool {
        kept.withLock { $0.isInDoubt }
    }

    /// The link is in doubt for another reason than a program's end: it was being
    /// proven when the app was left.
    func doubt() {
        kept.withLock { $0.isInDoubt = true }
    }

    /// The link proved itself.
    func proven() {
        kept.withLock { $0.isInDoubt = false }
    }

    /// Returns once nothing that the programs were sent waits to leave this side,
    /// and those that were closed said how they ended or ran out of their time.
    ///
    /// - Returns: Whether the link may be closed in order behind that: it is not in
    ///   doubt, so the machine said of every program that was closed here that it is
    ///   over, and none of them reads later what it was sent.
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

        return kept.withLock { !$0.isInDoubt }
    }
}
