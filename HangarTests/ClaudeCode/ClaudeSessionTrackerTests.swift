//
//  ClaudeSessionTrackerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit
@testable import HangarRelayTestSupport

/// What the tracker asks Claude Code and what it answers with, by itself. How its
/// answers end up in a tab, and when a tab asks, is in `ClaudeSessionStoreTests` and
/// `ClaudeSessionTests`.
///
/// The tracker asks a moment after it is told to. These tests wait until it says that
/// nothing is on its way any more, however long that takes on a busy Mac, and then
/// assert what happened. None waits for an amount of time.
@MainActor
struct ClaudeSessionTrackerTests {
    private static let delay = Duration.milliseconds(20)

    private static let tab = tabID(1, 1)
    private static let session = ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317")
    private static let claude = RunningProgram(pid: 42, executable: "/Users/me/.local/share/claude/versions/2.1.330")

    private let listing = FakeClaudeSessionListing()
    private let tracker: ClaudeSessionTracker

    /// Waits until every question the tracker was asked has been answered or dropped.
    private func settled() async {
        await waitUntil(timeout: .seconds(30)) { tracker.isIdle }
    }

    /// Claude Code is in the foreground of every tab, and lists the session.
    init() {
        listing.sessions[Self.claude.pid] = Self.session.id

        tracker = ClaudeSessionTracker(listing: listing, foregroundProgram: { _ in Self.claude }, delay: Self.delay)
    }

    @Test func sessionTheTabDoesNotHaveIsAnswered() async {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.find(in: Self.tab, known: nil)

        await settled()

        #expect(tracker.isIdle)

        #expect(answers == [.claudeSessionFound(Self.tab, Self.session)])
        #expect(listing.asked == [Self.claude])
    }

    /// Claude Code goes on listing the old session for a moment after `/clear`.
    @Test func sessionTheTabAlreadyHasIsAskedForOnceMoreAndNotAnswered() async {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.find(in: Self.tab, known: Self.session)

        await settled()

        #expect(tracker.isIdle)

        #expect(answers.isEmpty)
        #expect(listing.asked == [Self.claude, Self.claude])
    }

    @Test func answerGoesToTheTabThatWasAskedAbout() async {
        var tabs: [WorkspaceTab.ID] = []

        tracker.onAnswer = { tab, _ in tabs.append(tab) }
        tracker.find(in: tabID(2, 3), known: nil)

        await settled()

        #expect(tracker.isIdle)

        #expect(tabs == [tabID(2, 3)])
    }

    @Test func tabThatWasForgottenIsNotAskedAbout() async {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.find(in: Self.tab, known: nil)
        tracker.forget(Self.tab)

        await settled()

        #expect(tracker.isIdle)

        #expect(answers.isEmpty)
        #expect(listing.asked.isEmpty)
    }

    @Test func forgettingOneTabLeavesTheQuestionAboutAnother() async {
        var tabs: [WorkspaceTab.ID] = []

        tracker.onAnswer = { tab, _ in tabs.append(tab) }
        tracker.find(in: Self.tab, known: nil)
        tracker.find(in: tabID(1, 2), known: nil)
        tracker.forget(Self.tab)

        await settled()

        #expect(tracker.isIdle)

        #expect(tabs == [tabID(1, 2)])
    }

    @Test(arguments: [true, false])
    func whetherASessionCanBeResumedIsAnswered(canResume: Bool) async {
        var answers: [TabsAction] = []

        if !canResume {
            listing.emptySessions = [Self.session.id]
        }

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.check(Self.session, of: Self.tab)

        await settled()

        #expect(tracker.isIdle)

        #expect(answers == [.claudeSessionChecked(Self.tab, canResume: canResume)])
    }

    @Test func checkOfATabThatMovedTwiceAnswersUnderItsLastID() async {
        var answers: [(WorkspaceTab.ID, TabsAction)] = []

        tracker.onAnswer = { tab, action in answers.append((tab, action)) }
        tracker.check(Self.session, of: Self.tab)
        tracker.move(Self.tab, to: tabID(2, 3))
        tracker.move(tabID(2, 3), to: tabID(3, 5))

        await settled()

        #expect(tracker.isIdle)

        #expect(answers.map(\.0) == [tabID(3, 5)])
        #expect(answers.map(\.1) == [.claudeSessionChecked(tabID(3, 5), canResume: true)])
        #expect(tracker.checks.isEmpty)
    }

    /// The tabs reducer drops the answer: the tab is gone.
    @Test func checkOfATabThatClosedStillAnswersAndKeepsNothing() async {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.check(Self.session, of: Self.tab)
        tracker.forget(Self.tab)

        await settled()

        #expect(tracker.isIdle)

        #expect(answers == [.claudeSessionChecked(Self.tab, canResume: true)])
        #expect(tracker.checks.isEmpty)
    }
}
