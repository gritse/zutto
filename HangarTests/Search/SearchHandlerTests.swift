//
//  SearchHandlerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit
@testable import HangarRelayTestSupport

/// When a tab's terminal is searched: once the typing pauses, and at once for
/// everything else.
@MainActor
struct SearchHandlerTests {
    /// What the handler reported, in order.
    private final class Answers {
        var actions: [SearchAction] = []
    }

    /// Short, so that a test waits little, and long enough to type three letters in.
    private static let delay = Duration.milliseconds(50)

    private let sessions = FakeTerminalSessions()
    private let answers = Answers()
    private let tab = tabID(1, 1)

    private func makeHandler(delay: Duration? = SearchHandlerTests.delay) -> SearchHandler {
        let handler = SearchHandler(sessions: sessions, delay: delay)

        handler.onAction = { [answers] action, _ in
            answers.actions.append(action)
        }

        return handler
    }

    @Test func textThatIsBeingTypedIsSearchedForOnceTheTypingPauses() async {
        let handler = makeHandler()

        sessions.searchMatches = SearchMatches(index: 1, total: 3)

        handler.execute(.find(text: "e", isCaseSensitive: false, .latest), in: tab)
        handler.execute(.find(text: "er", isCaseSensitive: false, .latest), in: tab)
        handler.execute(.find(text: "err", isCaseSensitive: false, .latest), in: tab)

        #expect(sessions.calls.isEmpty)

        await waitUntil { !answers.actions.isEmpty }

        // One search for the word, and none for the letters before it.
        #expect(sessions.calls == [.search(tab, text: "err", isCaseSensitive: false, .latest)])
        #expect(answers.actions == [.matched(text: "err", SearchMatches(index: 1, total: 3))])
    }

    @Test func goingToTheNextMatchDoesNotWaitAndSearchesForTheTypedTextFirst() async throws {
        let handler = makeHandler()

        handler.execute(.find(text: "err", isCaseSensitive: false, .latest), in: tab)
        handler.execute(.find(text: "err", isCaseSensitive: false, .next), in: tab)

        let searches: [FakeTerminalSessions.Call] = [
            .search(tab, text: "err", isCaseSensitive: false, .latest),
            .search(tab, text: "err", isCaseSensitive: false, .next),
        ]

        #expect(sessions.calls == searches)

        // The search that waited ran with it, and does not run a second time.
        try await Task.sleep(for: Self.delay * 3)

        #expect(sessions.calls == searches)
    }

    @Test func closingTheFindBarDropsTheSearchThatWaited() async throws {
        let handler = makeHandler()

        handler.execute(.find(text: "err", isCaseSensitive: false, .latest), in: tab)
        handler.execute(.clear, in: tab)

        try await Task.sleep(for: Self.delay * 3)

        #expect(sessions.calls == [.clearSearch(tab)])
        #expect(answers.actions.isEmpty)
    }

    @Test func searchInOneTabDoesNotTakeThePlaceOfTheOneInAnother() async {
        let handler = makeHandler()
        let other = tabID(1, 2)

        handler.execute(.find(text: "err", isCaseSensitive: false, .latest), in: tab)
        handler.execute(.find(text: "warn", isCaseSensitive: false, .latest), in: other)

        await waitUntil { answers.actions.count == 2 }

        #expect(sessions.calls.count == 2)
        #expect(sessions.calls.contains(.search(tab, text: "err", isCaseSensitive: false, .latest)))
        #expect(sessions.calls.contains(.search(other, text: "warn", isCaseSensitive: false, .latest)))
    }

    @Test func withoutADelayTheTerminalIsSearchedAtOnce() {
        let handler = makeHandler(delay: nil)

        handler.execute(.find(text: "err", isCaseSensitive: true, .latest), in: tab)

        #expect(sessions.calls == [.search(tab, text: "err", isCaseSensitive: true, .latest)])
        #expect(answers.actions.count == 1)
    }

    @Test func selectionIsReadAtOnce() {
        let handler = makeHandler()

        sessions.selections[tab] = "banana"

        handler.execute(.readSelection, in: tab)

        #expect(answers.actions == [.selectionRead("banana")])
    }
}
