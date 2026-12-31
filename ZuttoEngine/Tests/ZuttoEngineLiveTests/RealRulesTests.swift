//
//  RealRulesTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoEngine

/// Rules that somebody changed in the app, at Zutto's own agent: it goes by them from that moment
/// on, and hands out what it wrote down of it.
@MainActor
@Suite(.enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(4)))
struct RealRulesTests {
    private static func change(_ phone: WatchedPhone, _ change: (inout NotificationRules) -> Void) async {
        var rules = NotificationRules.usual

        change(&rules)
        phone.store.setNotificationRules(rules)
        #expect(phone.store.notifications.rules == rules)
        #expect(await phone.made.eventually { phone.store.notifications.machines.map(\.rules) == [.has] })
    }

    @Test func aChangedRuleChangesWhatTheAgentDoes() async throws {
        let phone = try await WatchedPhone()

        // The app is in front with another tab, for which the usual rules tell it.
        try await phone.open(1)
        await Self.change(phone) { $0.finished.onPhone = .never }
        try await phone.report("done", in: 2)
        try await phone.staysQuiet(for: .seconds(15), "rules: finished elsewhere, never while the app is open")

        // Back to the usual, and the same once more.
        await Self.change(phone) { _ in }
        try await phone.report("working", in: 2)
        try await phone.isTold(9.5 ... 12, since: phone.report("done", in: 2), "rules: finished elsewhere, back to the usual")

        // Both are written down, the older one above.
        let id = phone.made.machine.id

        phone.store.loadNotificationLog(from: id)
        #expect(await phone.made.eventually { phone.store.notifications.logs[id]?.state == .loaded })

        let lines = phone.store.notifications.logs[id]?.lines ?? []
        let dropped = try #require(lines.firstIndex { $0.contains("is never told, as its rules say") })
        let told = try #require(lines.lastIndex { $0.contains("is told now") })

        #expect(dropped < told)
        #expect(lines[dropped].contains("finished"))

        await phone.end()
    }

    /// The agent drops what the app says that it had heard of: that is said as it finishes, and
    /// not with the next word, which can be 20 seconds away. It counts from then on, also for who
    /// leaves before it lasted as long as it has to.
    @Test func whatIsNeverToldStaysUntoldAfterThePersonLeft() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        await Self.change(phone) { $0.finished.onPhone = .never }
        try await phone.report("done", in: 2)
        try await phone.staysQuiet(for: .seconds(5), "rules: never while the app is open, for 5 s")
        phone.leave()
        try await phone.staysQuiet(for: .seconds(30), "rules: never while the app is open, then left")

        await phone.end()
    }

    /// Where the rules count nothing as seen, a question that is looked at waits until the person
    /// left, and ten seconds more: they may come back.
    @Test func whatIsNeverSeenIsToldOnceThePersonLeft() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        await Self.change(phone) { $0.needsYou.seenOnPhone = .never }
        try await phone.report("blocked", in: 1)
        try await phone.staysQuiet(for: .seconds(14), "rules: never seen, looked at")

        // Back within the ten seconds, by a glance at Control Centre and by leaving for real.
        phone.store.resignedActive()
        try await phone.staysQuiet(for: .seconds(6), "rules: never seen, Control Centre for 6 s")
        await phone.comeBack()
        try await phone.staysQuiet(for: .seconds(13), "rules: never seen, back from Control Centre")

        phone.leave()
        try await phone.staysQuiet(for: .seconds(5), "rules: never seen, away for 5 s")
        await phone.comeBack()
        try await phone.staysQuiet(for: .seconds(13), "rules: never seen, back in the app")

        try await phone.isTold(9.5 ... 12, since: phone.leave(), "rules: never seen, since they left")

        await phone.end()
    }

    @Test func whatIsNeverSeenIsToldAfterTheAppWasKilled() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        await Self.change(phone) { $0.needsYou.seenOnPhone = .never }
        try await phone.report("blocked", in: 1)
        try await phone.isTold(29 ... 33, since: phone.isCut(), "rules: never seen, since the app was killed")

        await phone.end()
    }

    /// The agent sends it, and the app shows it, though the person looks at the tab.
    @Test func aQuestionOnTheScreenIsToldWhereTheRulesSaySo() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)

        await Self.change(phone) {
            $0.needsYou.onPhone = .tells
            $0.needsYou.seenOnPhone = .never
        }

        try await phone.isTold(9.5 ... 12, since: phone.report("blocked", in: 1), "rules: a question on the screen, comes anyway")

        await phone.end()
    }
}
#endif
