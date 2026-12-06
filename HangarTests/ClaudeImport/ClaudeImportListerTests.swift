//
//  ClaudeImportListerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit
@testable import HangarRelayTestSupport

/// How Claude Code is asked for its sessions, for the import. It runs against a fake,
/// so Claude Code is never run.
@MainActor
struct ClaudeImportListerTests {
    private static let claude = RunningProgram(pid: 42, executable: "/Users/me/.local/share/claude/versions/2.1.330")
    private static let elsewhere = RunningClaudeSession.sample(7, folder: "/Users/me/src", name: "fix the build")

    private let listing = FakeClaudeSessionListing()
    private let lister: ClaudeImportLister
    private let answers = Answers()

    /// Every answer the lister reported, in order.
    private final class Answers {
        var all: [ClaudeImportAction] = []
    }

    init() {
        let programs = [tabID(1, 1): Self.claude]

        lister = ClaudeImportLister(listing: listing, foregroundProgram: { programs[$0] })

        lister.onAnswer = { [answers] in
            answers.all.append($0)
        }
    }

    @Test func sessionsAreReportedWithTheProcessesOfTheTabsThatWereNamed() async {
        listing.running = [.sample(42), Self.elsewhere]

        await lister.list(ownTabs: [tabID(1, 1), tabID(1, 2)]).value

        #expect(answers.all == [.listed([.sample(42), Self.elsewhere], ownProcesses: [42])])
    }

    @Test func tabThatWasNotNamedIsNotLookedAt() async {
        listing.running = [.sample(42)]

        await lister.list(ownTabs: [tabID(1, 2)]).value

        #expect(answers.all == [.listed([.sample(42)], ownProcesses: [])])
    }

    @Test func sessionThatNeverGotAPromptIsReportedAsOneWithoutAConversation() async {
        var fresh = RunningClaudeSession.sample(8)

        listing.running = [Self.elsewhere, fresh]
        listing.emptySessions = [fresh.id]

        await lister.list(ownTabs: []).value

        fresh.hasConversation = false

        #expect(answers.all == [.listed([Self.elsewhere, fresh], ownProcesses: [])])
    }

    @Test func failureToAskIsReported() async {
        listing.error = .notInstalled

        await lister.list(ownTabs: []).value

        #expect(answers.all == [.listFailed(message: "Claude Code was not found on this Mac.")])
    }

    @Test func questionThatWasEndedReportsNothing() async {
        listing.holdsAnswers = true
        listing.running = [Self.elsewhere]

        let question = lister.list(ownTabs: [])

        await waitUntil { listing.heldQuestions == 1 }

        lister.cancel()
        listing.answerHeldQuestions()

        await question.value

        #expect(answers.all.isEmpty)
    }

    @Test func failureOfAQuestionThatWasEndedIsNotReported() async {
        listing.holdsAnswers = true

        let question = lister.list(ownTabs: [])

        await waitUntil { listing.heldQuestions == 1 }

        lister.cancel()
        listing.error = .couldNotRun(reason: "It was ended.")
        listing.answerHeldQuestions()

        await question.value

        #expect(answers.all.isEmpty)
    }

    @Test func newerQuestionEndsTheOneBeforeIt() async {
        listing.holdsAnswers = true
        listing.running = [Self.elsewhere]

        let first = lister.list(ownTabs: [])

        await waitUntil { listing.heldQuestions == 1 }

        listing.running = [.sample(8)]

        let second = lister.list(ownTabs: [])

        await waitUntil { listing.heldQuestions == 2 }

        listing.answerHeldQuestions()

        await first.value
        await second.value

        #expect(answers.all == [.listed([.sample(8)], ownProcesses: [])])
    }
}
