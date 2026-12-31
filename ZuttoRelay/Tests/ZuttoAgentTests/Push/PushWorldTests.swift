//
//  PushWorldTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing

/// A person at two Macs and with an iPhone, tabs that work, ask, fail and finish on another machine,
/// with tasks of their own, apps that say facts over connections that drop, hang and die unheard,
/// one of them over two at a time, an agent that starts again, a machine that sleeps and clocks that
/// are set, and two phones, one with the usual rules and one with some at random: made up anew by
/// each seed, for forty minutes (`PushWorld`). It knows the truth, which the decider is only told
/// of, and holds it to that:
///
/// - nothing is sent twice, before it lasted, in the first half a minute, or before the while after
///   somebody left is over;
/// - nothing is sent that an app showed to the person, when its word arrived, or that is to be
///   dropped;
/// - nothing is sent about a tab to a person who sits at a connected Mac, or who has the tab on the
///   screen of the connected iPhone, also while the agent takes a dead connection for a newer one;
/// - whatever could be sent is, within seconds, the most urgent first, though something else is tried;
/// - and nothing is lost: in the end all that stands arrived, but for what was seen or dropped.
///
/// `ZUTTO_PUSH_SEEDS` says how many seeds, 100 without it, `ZUTTO_PUSH_FIRST` the first of them,
/// and `ZUTTO_PUSH_SEED` prints the history of one.
struct PushWorldTests {
    @Test func everySeedKeepsWhatIsPromised() {
        if let seed = ProcessInfo.processInfo.environment["ZUTTO_PUSH_SEED"].flatMap(Int.init) {
            var world = PushWorld(seed: seed, isTold: true)

            world.play()
            #expect(world.problems == [])

            return
        }

        let seeds = ProcessInfo.processInfo.environment["ZUTTO_PUSH_SEEDS"].flatMap(Int.init) ?? 100
        let first = ProcessInfo.processInfo.environment["ZUTTO_PUSH_FIRST"].flatMap(Int.init) ?? 1
        var total = PushWorld.Counts()
        var wrong = 0

        for seed in first..<(first + seeds) {
            var world = PushWorld(seed: seed)

            world.play()
            total.add(world.counts)

            for problem in world.problems.prefix(3) where wrong < 40 {
                wrong += 1
                Issue.record("seed \(seed): \(problem)")
            }
        }

        print("PLAYED \(seeds) seeds: \(total)")

        // They do play what they are for.
        #expect(total.sent > seeds)
        #expect(total.seen > seeds)
        #expect(total.dropped > seeds / 10)
        #expect(total.restarts > 0 && total.sleeps > 0 && total.clocks > 0 && total.hangs > 0 && total.unheard > 0 && total.crashes > 0)
    }
}
