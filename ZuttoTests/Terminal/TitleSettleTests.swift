//
//  TitleSettleTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The settle a tab's title is passed on after. A test waits until nothing is on its
/// way any more, and then looks at what was passed on. It waits long: at the start of a
/// full run the main actor is busy for seconds.
@MainActor
struct TitleSettleTests {
    private static let short = TitleSettle.Times(delay: .milliseconds(20), longest: .milliseconds(200))
    private static let patience = Duration.seconds(60)

    @Test func titleIsPassedOnOnceItHeld() async {
        let settle = TitleSettle(Self.short)
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }
        settle.take("vim")

        #expect(passed.isEmpty)

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(passed == ["vim"])
    }

    /// What a shell that names its tab after the running command does for `ls`: the
    /// command as the title, and none again at the prompt, a moment later.
    @Test func titleOfACommandThatIsOverAtOnceIsNeverPassedOn() async {
        let settle = TitleSettle(Self.short)
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }
        settle.take("")

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        settle.take("ls")
        settle.take("")

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(passed == [""])
    }

    @Test func burstOfTitlesEndsInTheLastOne() async {
        let settle = TitleSettle(Self.short)
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }

        for title in ["one", "two", "three"] {
            settle.take(title)
        }

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(passed == ["three"])
    }

    @Test func titleThatWasPassedOnLastIsNotPassedOnAgain() async {
        let settle = TitleSettle(Self.short)
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }
        settle.take("vim")

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        settle.take("vim")

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(passed == ["vim"])
    }

    /// The tab may have another title by now, from somewhere else.
    @Test func sameTitleIsPassedOnAgainOnceWhatWasPassedOnIsForgotten() async {
        let settle = TitleSettle(Self.short)
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }
        settle.take("vim")

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        settle.forgetWhatWasPassedOn()
        settle.take("vim")

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(passed == ["vim", "vim"])
    }

    @Test func titleThatWaitsIsDroppedWhenItIsCancelled() async {
        let settle = TitleSettle(Self.short)
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }
        settle.take("vim")
        settle.cancel()

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(passed.isEmpty)
    }

    /// A title a program animates never holds: it is passed on all the same, and the
    /// last one in the end.
    @Test func titleThatKeepsChangingIsPassedOnWithinTheLongestWait() async throws {
        let settle = TitleSettle(TitleSettle.Times(delay: .milliseconds(200), longest: .milliseconds(400)))
        var passed: [String] = []

        settle.onSettled = { passed.append($0) }

        // Titles far closer together than the delay, for far longer than the longest wait.
        for number in 1...60 {
            settle.take("title \(number)")

            try await Task.sleep(for: .milliseconds(20))
        }

        let passedDuringTheBurst = passed

        await waitUntil(timeout: Self.patience) { settle.isIdle }

        #expect(!passedDuringTheBurst.isEmpty)
        #expect(passed.last == "title 60")
    }
}
