//
//  RulesAndLogTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
import ZuttoEngine
@testable import ZuttoMobile

/// What the page about the rules shows of a time, and of a machine's log.
struct RulesAndLogTests {
    private static let finished = "2026-12-31 08:31:19.002 +0100  tab 8F3A0C52 finished, and phone 5C0D1E2F is not told"

    @Test func aLineHasItsTimeAndTheNameOfItsTab() {
        let line = LogLine(Self.finished, at: 3, tabs: ["8F3A0C52": "fix login", "00000000": "other"])

        #expect(line.date == "2026-12-31")
        #expect(line.time == "08:31:19")
        #expect(line.text == "tab 8F3A0C52 “fix login” finished, and phone 5C0D1E2F is not told")
        #expect(LogLine(Self.finished, at: 3).text == "tab 8F3A0C52 finished, and phone 5C0D1E2F is not told")
    }

    /// Whatever a later machine writes is there to read.
    @Test(arguments: ["", "something else", "2026-12-31 08:31:19 no fraction", "tab 8F3A0C52"])
    func aLineOfAnotherFormIsShownAsItIs(text: String) {
        let line = LogLine(text, at: 0, tabs: ["8F3A0C52": "fix login"])

        #expect(line.text == text)
        #expect(line.time == nil)
    }

    @Test func theLinesStandUnderTheirDays() {
        let before = Self.finished.replacing("2026-12-31", with: "2026-12-30")
        let days = LogLine.days(of: ["cut", before, "more of it", Self.finished, Self.finished], tabs: [:])

        #expect(days.map(\.date) == [nil, "2026-12-30", "2026-12-31"])
        #expect(days.map(\.lines.count) == [1, 2, 2])
        #expect(days.flatMap(\.lines).map(\.id) == Array(0 ..< 5))
        #expect(LogLine.days(of: [], tabs: [:]).isEmpty)
    }

    /// As the agent has it: the first eight letters of the session's id, whatever the machine's.
    @Test @MainActor func aTabIsFoundByWhatTheLogSaysOfIt() async throws {
        let store = ZuttoStore.preview(.notifications)

        await store.director?.settle()

        let machine = try #require(store.machines.first)

        store.loadNotificationLog(from: machine.id)
        await store.director?.settle()

        let log = try #require(store.notifications.logs[machine.id])
        let tab = try #require(machine.workspaces?.first?.tabs.first)

        #expect(log.state == .loaded)
        #expect(log.lines.contains { $0.contains("tab \(LogLine.short(tab.id))") })
    }

    /// Only where there is one: rules that the page does not know have none.
    @Test func thePageSpeaksOfADotWhereOneIsShown() throws {
        var notifications = Notifications()

        #expect(notifications.ownRulesText == nil)

        notifications.hasOwnRules = true

        let unknown = try String(localized: #require(notifications.ownRulesText))

        #expect(!unknown.contains("dot"))
        #expect(unknown.contains("does not know"))

        notifications.rules.finished.wait = 60
        #expect(try String(localized: #require(notifications.ownRulesText)).contains("orange dot"))
    }

    /// A time that somebody else chose is not lost by opening the menu.
    @Test func aTimeThatIsNoChoiceIsThereToo() {
        #expect(SecondsPicker.all([10, 60], with: 60, hasUnlimited: false) == [10, 60])
        #expect(SecondsPicker.all([10, 60], with: 45, hasUnlimited: false) == [10, 45, 60])
        #expect(SecondsPicker.all([30, 60], with: 0, hasUnlimited: true) == [30, 60])
        #expect(SecondsPicker.all([30, 60], with: 0, hasUnlimited: false) == [0, 30, 60])
    }
}
