//
//  NewsTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// The tabs that want something of the person, as the filtered list shows them.
@MainActor
struct NewsTests {
    @Test func tabsAreInSectionsByWhatTheyWant() {
        let store = ZuttoStore.preview(.needsYou)
        let sections = NewsSection.sections(of: store.tabsWithNews)

        #expect(sections.map(\.signal) == [.needsYou, .failed, .finished])
        #expect(sections.map(\.tabs.count) == [3, 1, 2])

        // Every one is in one, and in the order it came.
        #expect(sections.flatMap(\.tabs).map(\.id) == store.tabsWithNews.map(\.id))
    }

    @Test func whatWorksAndWhatIsIdleCanBeAdded() {
        let store = ZuttoStore.preview(.everyday)
        var filter = NewsFilter(isOn: true)

        #expect(filter.sections(in: store).map(\.signal) == [.needsYou, .failed, .finished])
        #expect(filter.words == "Needs Attention")

        filter.showsWorking = true
        #expect(filter.sections(in: store).map(\.signal) == [.needsYou, .failed, .finished, .working])
        #expect(filter.words == "Needs Attention, Working")

        filter.showsIdle = true

        let sections = filter.sections(in: store)

        #expect(sections.map(\.signal) == [.needsYou, .failed, .finished, .working, .idle])

        // As many of each as the store counts.
        #expect(sections.last?.tabs.count == store.tabs(showing: [.idle]).count)
        #expect(store.tabs(showing: Set(TabSignal.allCases.filter(\.isNews))).count == store.tabsWithNews.count)
    }

    /// What it had last is not what it does now.
    @Test func aMachineInTroubleAddsNothing() throws {
        let store = ZuttoStore.preview([
            PreviewMachine("Off", standing: .troubled(Trouble(.noAnswer)), items: [
                .workspace("Work", tabs: [PreviewTab("claude", signal: .working, runsClaudeCode: true)]),
            ]),
        ])

        #expect(store.machines.first?.workspaces?.first?.tabs.count == 1)
        #expect(store.tabs(showing: [.working]).isEmpty)
    }

    @Test func aSectionWithNothingInItIsLeftOut() {
        let store = ZuttoStore.preview(.needsYou)
        let failed = store.tabsWithNews.filter { $0.signal == .failed }

        #expect(NewsSection.sections(of: failed).map(\.signal) == [.failed])
        #expect(NewsSection.sections(of: []).isEmpty)
    }

    @Test(arguments: [
        (-300, "now"), (0, "now"), (59, "now"), (60, "1m"), (119, "1m"), (59 * 60, "59m"),
        (3600, "1h"), (7199, "1h"), (3 * 86400 + 5000, "3d"),
    ])
    func aWaitIsSaidShort(seconds: Int, text: String) {
        let now = Date(timeIntervalSince1970: 1_798_000_000)

        #expect(WaitingTime.text(since: now - TimeInterval(seconds), now: now, locale: Locale(identifier: "en_US")) == text)
    }
}
