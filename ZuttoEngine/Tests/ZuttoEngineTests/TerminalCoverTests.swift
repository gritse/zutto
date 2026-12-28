//
//  TerminalCoverTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine

/// What lies over a tab's terminal, as a table over every combination of what it is
/// made from: one thing at a time, the first row that holds.
@Suite
struct TerminalCoverTests {
    private static let trouble = Trouble(.noAnswer, isTriedAgain: true)

    private static let phases: [SessionAttachmentPhase] = [
        .unattached, .rejoining, .attached, .detached,
        .reconnecting(hasView: true), .reconnecting(hasView: false),
        .lost(.replaced), .lost(.olderVersion), .lost(.otherVersion), .lost(.noAnswer), .lost(.unreachable), .lost(.connectionLost),
        .lost(.sessionEnded), .lost(.protocolError), .lost(.couldNotReach(.sessionsRefused)), .lost(.couldNotReach(.timedOut)),
        .lost(.couldNotStart(.timedOut)),
    ]

    /// One combination.
    struct Case: Sendable, CustomTestStringConvertible {
        var phase: SessionAttachmentPhase
        var isSlow: Bool
        var takesBack: Bool
        var facts: TabFacts

        var cover: TerminalCover? {
            TerminalCover.over(phase, isSlow: isSlow, takesBack: takesBack, facts)
        }

        var testDescription: String {
            "\(phase), slow \(isSlow), there \(facts.isThere), machine \(facts.isMachineListed), list \(facts.isListKnown)/\(facts.isListed), "
                + "ending \(String(describing: facts.ending)), connected \(facts.isConnected), trouble \(facts.trouble != nil), elsewhere \(facts.isShownElsewhere), takes back \(takesBack)"
        }
    }

    /// The rows of the table, in order: the first that holds says the cover.
    private static let rows: [(name: String, holds: @Sendable (Case) -> Bool, cover: @Sendable (Case) -> TerminalCover?)] = [
        ("its machine is not listed", { !$0.facts.isMachineListed }, { _ in .gone }),
        ("it is not in its machine's list", { $0.facts.isListKnown && !$0.facts.isListed }, { _ in .gone }),
        ("its session ended", { $0.facts.ending != nil }, { .ended($0.facts.ending ?? .unknown) }),
        ("its shell ended under it", { $0.phase == .lost(.sessionEnded) }, { _ in .ended(.unknown) }),
        ("another Zutto took it", { $0.phase == .lost(.replaced) }, { _ in .shownElsewhere }),
        ("an older version", { $0.phase == .lost(.olderVersion) }, { _ in .failed(TerminalFailure(.olderVersion)) }),
        ("a newer version", { $0.phase == .lost(.otherVersion) }, { _ in .failed(TerminalFailure(.thisAppTooOld)) }),
        ("the app is away", { !$0.facts.isThere }, { _ in .reconnecting(nil) }),
        ("it waits for its machine", { $0.phase.isReconnecting }, { .reconnecting($0.facts.trouble) }),
        ("not attached, its machine not connected", { $0.phase != .attached && !$0.facts.isConnected }, { .reconnecting($0.facts.trouble) }),
        ("no answer", { $0.phase == .lost(.noAnswer) }, { _ in .failed(TerminalFailure(.noAnswer)) }),
        ("too many sessions", { $0.phase == .lost(.couldNotReach(.sessionsRefused)) }, { _ in .failed(TerminalFailure(.tooManySessions)) }),
        ("not started", { [.lost(.unreachable), .lost(.couldNotStart(.timedOut))].contains($0.phase) }, { _ in .failed(TerminalFailure(.notStarted)) }),
        ("lost otherwise", { $0.phase.loss != nil }, { _ in .failed(TerminalFailure(.connectionFailed)) }),
        ("attached", { $0.phase == .attached }, { _ in nil }),
        ("another Zutto shows it, its machine says", { $0.facts.isShownElsewhere && !$0.takesBack }, { _ in .shownElsewhere }),
        ("on its way", { _ in true }, { .opening(isSlow: $0.isSlow) }),
    ]

    private static let all: [Case] = {
        var cases: [Case] = []

        for phase in phases {
            for bits in 0..<(1 << 9) {
                func bit(_ index: Int) -> Bool {
                    bits & (1 << index) != 0
                }

                var facts = TabFacts()

                facts.isThere = bit(0)
                facts.isMachineListed = bit(1)
                facts.isListKnown = bit(2)
                facts.isListed = bit(2) && bit(3)
                facts.ending = bit(4) ? .lost : nil
                facts.isConnected = bit(5)
                facts.trouble = !bit(5) && bit(6) ? trouble : nil
                facts.isShownElsewhere = bit(7)

                cases.append(Case(phase: phase, isSlow: bits % 3 == 0, takesBack: bit(8), facts: facts))
            }
        }

        return cases
    }()

    @Test func everyCombinationHasTheCoverOfTheFirstRowThatHolds() {
        var used: Set<String> = []

        for one in Self.all {
            guard let row = Self.rows.first(where: { $0.holds(one) }) else {
                Issue.record("no row for \(one.testDescription)")

                continue
            }

            used.insert(row.name)

            let cover = one.cover

            #expect(cover == row.cover(one), "\(row.name): \(one.testDescription)")
        }

        // Every row is the first that holds for something.
        #expect(used.count == Self.rows.count, "rows never reached: \(Self.rows.map(\.name).filter { !used.contains($0) })")
    }

    /// What a screen counts on, said without the table.
    @Test func nothingCoversAnAttachedTabWhoseSessionRunsWhileTheAppIsInFront() {
        for one in Self.all where one.phase == .attached && one.facts.isThere && one.facts.isMachineListed && one.facts.ending == nil {
            guard !one.facts.isListKnown || one.facts.isListed else {
                continue
            }

            #expect(one.cover == nil, "\(one.testDescription)")
        }
    }

    @Test func aTabThatIsNotOpenIsOneThatWaitsToAttach() {
        var facts = TabFacts()

        facts.isThere = true
        facts.isMachineListed = true
        facts.isListKnown = true
        facts.isListed = true
        facts.isConnected = true
        facts.isLinkSure = true

        let shown = TerminalShown(nil, facts)

        #expect(shown == TerminalShown(OpenTab(WorkspaceTab.ID(machine: Bench.machineID(1), session: "S")), facts))
        #expect(shown.cover == .opening(isSlow: false))
        #expect(!shown.hasPicture)
        #expect(!shown.takesInput)
        #expect(shown.doubtful == nil)
    }

    /// What covers the terminal means no input, over every combination of the
    /// table: nothing is typed into a terminal the person cannot see. And typing is
    /// taken only by a tab that is attached and in its machine's list, whose session
    /// did not end, with the app in front and its machine's link not in doubt.
    @Test func aCoverMeansNoInputAndTypingIsTakenOnlyWhileAttachedInFrontAndNotInDoubt() {
        var taking = 0

        for one in Self.all {
            for bits in 0..<4 {
                var facts = one.facts
                var open = OpenTab(WorkspaceTab.ID(machine: Bench.machineID(1), session: "S"))

                facts.isLinkSure = bits & 1 != 0
                open.attachment = SessionAttachment(phase: one.phase)
                open.attach = bits & 2 != 0 ? 1 : nil
                open.isSlow = one.isSlow
                open.takesBack = one.takesBack

                let shown = TerminalShown(open, facts)
                let isInItsList = facts.isMachineListed && (!facts.isListKnown || facts.isListed)
                let wanted = one.phase == .attached && isInItsList && facts.ending == nil && facts.isThere && bits == 3

                #expect(shown.cover == nil || !shown.takesInput, "covered, and takes input: \(one.testDescription)")
                #expect(shown.takesInput == wanted, "\(one.testDescription), \(bits)")
                #expect(open.takesInput(facts) == shown.takesInput)

                taking += shown.takesInput ? 1 : 0
            }
        }

        #expect(taking > 0)
    }

    @Test func everyFailureHasASentenceAndSaysWhetherTryingAgainHelps() {
        for kind in TerminalFailure.Kind.allCases {
            let failure = TerminalFailure(kind)

            #expect(!String(localized: failure.explanation).isEmpty)
            #expect(failure.canTryAgain == (![.olderVersion, .thisAppTooOld].contains(kind)))
        }
    }
}
