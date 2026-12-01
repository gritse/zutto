//
//  AppTerminationTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import Hangar

/// What the app is told when it asks whether it may quit. The window answers at once
/// or later, and the app is told the same either way.
@MainActor
struct AppTerminationTests {
    /// The replies the app was given after it was told to wait.
    private final class Replies {
        var given: [Bool] = []
    }

    private let replies = Replies()
    private let termination: AppTermination

    init() {
        let replies = replies

        termination = AppTermination(terminate: {}, reply: { replies.given.append($0) })
    }

    @Test func answerThatComesWhileTheAppAsksIsWhatTheAppIsToldOnReturn() {
        let yes = termination.shouldTerminate {
            termination.answer(true)
        }

        let no = termination.shouldTerminate {
            termination.answer(false)
        }

        #expect(yes == .terminateNow)
        #expect(no == .terminateCancel)
        #expect(replies.given.isEmpty)
    }

    @Test func appThatGetsNoAnswerWhileItAsksIsToldToWaitAndGetsTheAnswerLater() {
        let reply = termination.shouldTerminate {}

        #expect(reply == .terminateLater)
        #expect(replies.given.isEmpty)

        termination.answer(true)

        #expect(replies.given == [true])
    }

    @Test func answerThatComesLaterIsPassedOnOnce() {
        _ = termination.shouldTerminate {}

        termination.answer(false)
        termination.answer(false)

        #expect(replies.given == [false])
    }

    @Test func answerNobodyAskedForIsNotPassedOn() {
        termination.answer(true)

        #expect(replies.given.isEmpty)
    }

    @Test func appThatAsksAgainWhileItWaitsGoesOnWaitingForTheOneAnswer() {
        _ = termination.shouldTerminate {}

        let again = termination.shouldTerminate {}

        termination.answer(true)

        #expect(again == .terminateLater)
        #expect(replies.given == [true])
    }
}
