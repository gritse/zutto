//
//  ClaudeSessionTrackerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the tracker asks Claude Code and what it answers with, by itself. How its
/// answers end up in a tab, and when a tab asks, is in `ClaudeSessionStoreTests` and
/// `ClaudeSessionTests`.
///
/// The tracker asks a moment after it is told to. These tests wait for real time to
/// pass, far longer than that moment, and assert what happened, not how long it took.
@MainActor
struct ClaudeSessionTrackerTests {
    private static let delay = Duration.milliseconds(20)
    private static let longEnough = Duration.milliseconds(1500)

    private static let tab = tabID(1, 1)
    private static let session = ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317")
    private static let claude = RunningProgram(pid: 42, executable: "/Users/me/.local/share/claude/versions/2.1.330")

    private let listing = FakeClaudeSessionListing()
    private let tracker: ClaudeSessionTracker

    /// Claude Code is in the foreground of every tab, and lists the session.
    init() {
        listing.sessions[Self.claude.pid] = Self.session.id

        tracker = ClaudeSessionTracker(listing: listing, foregroundProgram: { _ in Self.claude }, delay: Self.delay)
    }

    @Test func sessionTheTabDoesNotHaveIsAnswered() async throws {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.find(in: Self.tab, known: nil)

        try await Task.sleep(for: Self.longEnough)

        #expect(answers == [.claudeSessionFound(Self.tab, Self.session)])
        #expect(listing.asked == [Self.claude])
    }

    /// Claude Code goes on listing the old session for a moment after `/clear`.
    @Test func sessionTheTabAlreadyHasIsAskedForOnceMoreAndNotAnswered() async throws {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.find(in: Self.tab, known: Self.session)

        try await Task.sleep(for: Self.longEnough)

        #expect(answers.isEmpty)
        #expect(listing.asked == [Self.claude, Self.claude])
    }

    @Test func answerGoesToTheTabThatWasAskedAbout() async throws {
        var tabs: [WorkspaceTab.ID] = []

        tracker.onAnswer = { tab, _ in tabs.append(tab) }
        tracker.find(in: tabID(2, 3), known: nil)

        try await Task.sleep(for: Self.longEnough)

        #expect(tabs == [tabID(2, 3)])
    }

    @Test func tabThatWasForgottenIsNotAskedAbout() async throws {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.find(in: Self.tab, known: nil)
        tracker.forget(Self.tab)

        try await Task.sleep(for: Self.longEnough)

        #expect(answers.isEmpty)
        #expect(listing.asked.isEmpty)
    }

    @Test func forgettingOneTabLeavesTheQuestionAboutAnother() async throws {
        var tabs: [WorkspaceTab.ID] = []

        tracker.onAnswer = { tab, _ in tabs.append(tab) }
        tracker.find(in: Self.tab, known: nil)
        tracker.find(in: tabID(1, 2), known: nil)
        tracker.forget(Self.tab)

        try await Task.sleep(for: Self.longEnough)

        #expect(tabs == [tabID(1, 2)])
    }

    @Test(arguments: [true, false])
    func whetherASessionCanBeResumedIsAnswered(canResume: Bool) async throws {
        var answers: [TabsAction] = []

        if !canResume {
            listing.emptySessions = [Self.session.id]
        }

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.check(Self.session, of: Self.tab)

        try await Task.sleep(for: Self.longEnough)

        #expect(answers == [.claudeSessionChecked(Self.tab, canResume: canResume)])
    }

    @Test func checkOfATabThatMovedTwiceAnswersUnderItsLastID() async throws {
        var answers: [(WorkspaceTab.ID, TabsAction)] = []

        tracker.onAnswer = { tab, action in answers.append((tab, action)) }
        tracker.check(Self.session, of: Self.tab)
        tracker.move(Self.tab, to: tabID(2, 3))
        tracker.move(tabID(2, 3), to: tabID(3, 5))

        try await Task.sleep(for: Self.longEnough)

        #expect(answers.map(\.0) == [tabID(3, 5)])
        #expect(answers.map(\.1) == [.claudeSessionChecked(tabID(3, 5), canResume: true)])
        #expect(tracker.checks.isEmpty)
    }

    /// The tabs reducer drops the answer: the tab is gone.
    @Test func checkOfATabThatClosedStillAnswersAndKeepsNothing() async throws {
        var answers: [TabsAction] = []

        tracker.onAnswer = { _, action in answers.append(action) }
        tracker.check(Self.session, of: Self.tab)
        tracker.forget(Self.tab)

        try await Task.sleep(for: Self.longEnough)

        #expect(answers == [.claudeSessionChecked(Self.tab, canResume: true)])
        #expect(tracker.checks.isEmpty)
    }
}
