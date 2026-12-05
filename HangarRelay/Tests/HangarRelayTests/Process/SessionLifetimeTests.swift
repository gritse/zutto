//
//  SessionLifetimeTests.swift
//  HangarTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// When a session is done, as a table: what the server told so far, and what follows
/// from the last of it.
struct SessionLifetimeTests {
    typealias Step = SessionLifetime.Step

    /// A lifetime that was told these, in order.
    private func lifetime(after events: [SessionServerEvent]) -> SessionLifetime {
        var lifetime = SessionLifetime()

        for event in events {
            _ = lifetime.take(event)
        }

        return lifetime
    }

    @Test(arguments: [
        // A window comes and goes before any shell was started.
        ([], SessionServerEvent.windowConnected, Step.goOn),
        ([], .windowGone, .end(.windowGoneWithoutAShell)),
        ([.windowConnected], .windowGone, .end(.windowGoneWithoutAShell)),

        // The shell runs: the session goes on without its window.
        ([.windowConnected], .shellStarted, .goOn),
        ([.windowConnected, .shellStarted], .windowGone, .goOnWithoutAWindow),
        ([.windowConnected, .shellStarted, .windowGone], .windowConnected, .goOn),
        ([.windowConnected, .shellStarted, .windowGone], .windowGone, .goOnWithoutAWindow),
        ([.windowConnected, .shellStarted, .windowGone, .windowConnected], .windowGone, .goOnWithoutAWindow),

        // The shell ends with nobody there.
        ([.windowConnected, .shellStarted, .windowGone], .shellEnded, .end(.shellEndedWithoutAWindow)),
        ([.shellEnded], .shellEnded, .end(.shellEndedWithoutAWindow)),

        // The shell ends with its window there, which still reads what it left.
        ([.windowConnected, .shellStarted], .shellEnded, .goOn),
        ([.windowConnected, .shellStarted, .shellEnded], .windowGone, .end(.windowGoneWithoutAShell)),

        // A shell that could not be started is one that ended.
        ([.windowConnected, .shellStarted, .shellEnded], .windowConnected, .goOn),
    ] as [([SessionServerEvent], SessionServerEvent, Step)])
    func whatFollowsFromWhatTheServerTells(before: [SessionServerEvent], event: SessionServerEvent, expected: Step) {
        var lifetime = lifetime(after: before)

        #expect(lifetime.take(event) == expected)
    }

    @Test(arguments: [
        // Nobody came, and nothing runs.
        ([], Step.end(.nobodyCame)),

        // A window is there, also one that has not had a shell started yet.
        ([.windowConnected], .goOn),
        ([.windowConnected, .shellStarted], .goOn),

        // A shell runs on without its window.
        ([.windowConnected, .shellStarted, .windowGone], .goOn),
    ] as [([SessionServerEvent], Step)])
    func whatFollowsWhenTheTimeForAFirstWindowRanOut(before: [SessionServerEvent], expected: Step) {
        #expect(lifetime(after: before).firstWindowTimeRanOut() == expected)
    }

    @Test func lifetimeKnowsWhereItsShellAndItsWindowAre() {
        #expect(lifetime(after: []).shell == .notStarted)
        #expect(!lifetime(after: []).hasWindow)
        #expect(lifetime(after: [.windowConnected, .shellStarted]).shell == .running)
        #expect(lifetime(after: [.windowConnected, .shellStarted]).hasWindow)
        #expect(lifetime(after: [.windowConnected, .shellStarted, .shellEnded]).shell == .ended)
        #expect(!lifetime(after: [.windowConnected, .windowGone]).hasWindow)
    }
}
