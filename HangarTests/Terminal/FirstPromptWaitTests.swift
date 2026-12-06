//
//  FirstPromptWaitTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// These tests wait for real time to pass, a few milliseconds at a time. They assert what
/// ran, not how long it took, and wait far longer than a delay before they look. A delay
/// that must not run out within a test is half a minute.
@MainActor
struct FirstPromptWaitTests {
    private static let short = Duration.milliseconds(20)
    private static let never = Duration.seconds(30)
    private static let longEnough = Duration.milliseconds(300)

    @Test func workRunsOnceTheShellHasGoneQuiet() async throws {
        let wait = FirstPromptWait(quietTime: Self.short, lastChance: Self.never)
        var runs = 0

        wait.start { runs += 1 }
        wait.shellPrinted()

        #expect(runs == 0)

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 1)
        #expect(!wait.isWaiting)
    }

    @Test func nothingRunsWhileTheShellHasPrintedNothing() async throws {
        let wait = FirstPromptWait(quietTime: Self.short, lastChance: Self.never)
        var runs = 0

        wait.start { runs += 1 }

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 0)
        #expect(wait.isWaiting)
    }

    /// The shell prints every 150 milliseconds, for longer than the 300 it has to be
    /// quiet for. Had the first print alone counted, the work would have run by the end.
    @Test func shellThatKeepsPrintingPushesTheMomentBack() async throws {
        let wait = FirstPromptWait(quietTime: .milliseconds(300), lastChance: Self.never)
        var runs = 0

        wait.start { runs += 1 }

        for _ in 1...4 {
            wait.shellPrinted()

            try await Task.sleep(for: .milliseconds(150))
        }

        #expect(runs == 0)

        try await Task.sleep(for: .milliseconds(600))

        #expect(runs == 1)
    }

    @Test func shellThatPrintsNothingGetsItsTurnAtTheLastChance() async throws {
        let wait = FirstPromptWait(quietTime: Self.never, lastChance: Self.short)
        var runs = 0

        wait.start { runs += 1 }

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 1)
    }

    /// The shell went quiet and the work ran. The last chance comes after that.
    @Test func workRunsOnlyOnce() async throws {
        let wait = FirstPromptWait(quietTime: Self.short, lastChance: .milliseconds(100))
        var runs = 0

        wait.start { runs += 1 }
        wait.shellPrinted()

        try await Task.sleep(for: Self.longEnough)

        wait.shellPrinted()

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 1)
    }

    @Test func cancelledWaitRunsNothing() async throws {
        let wait = FirstPromptWait(quietTime: Self.short, lastChance: Self.short)
        var runs = 0

        wait.start { runs += 1 }
        wait.shellPrinted()
        wait.cancel()

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 0)
        #expect(!wait.isWaiting)
    }

    @Test func whatTheShellPrintsWithoutAWaitStartsNothing() async throws {
        let wait = FirstPromptWait(quietTime: Self.short, lastChance: Self.never)
        var runs = 0

        wait.shellPrinted()
        wait.start { runs += 1 }

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 0)
    }

    @Test func waitThatIsStartedAgainRunsTheLaterWorkOnly() async throws {
        let wait = FirstPromptWait(quietTime: Self.short, lastChance: Self.never)
        var ran: [String] = []

        wait.start { ran.append("first") }
        wait.shellPrinted()
        wait.start { ran.append("second") }

        try await Task.sleep(for: Self.longEnough)

        #expect(ran.isEmpty)

        wait.shellPrinted()

        try await Task.sleep(for: Self.longEnough)

        #expect(ran == ["second"])
    }
}
