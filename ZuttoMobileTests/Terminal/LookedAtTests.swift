//
//  LookedAtTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// Whether the person looks at an open tab, by which its machine's agent decides whether a phone
/// is told, and the tab's dot whether what finished is still news: with the app's own screens.
@MainActor
@Suite(.timeLimit(.minutes(2)), .serialized)
struct LookedAtTests {
    private let store: ZuttoStore
    private let tab: WorkspaceTab

    init() async throws {
        store = ZuttoStore.preview()
        await store.director?.settle()
        tab = try #require(store.machines.first?.workspaces?.first { $0.tabs.count > 1 }?.tabs.first)
        store.director?.set(.working, of: tab.id)
        await store.director?.settle()
    }

    private func open(_ pager: TabPager) throws -> HostedScreen {
        try HostedScreen(
            NavigationStack {
                TerminalScreen(id: tab.id, pictures: TerminalPictures(), drafts: MessageDrafts(store.messages), pager: pager)
            }
            .modifier(FailureAlert())
            .environment(store)
        )
    }

    private var isLookedAt: Bool {
        store.state.watched == tab.id
    }

    /// The cards lie over the terminal, which stays where it is, not to be seen. What finishes
    /// meanwhile is news, until the person is back at the tab.
    @Test func nobodyLooksAtTheTerminalBehindTheCards() async throws {
        let pager = TabPager(tab.id)
        let screen = try open(pager)

        defer { screen.close() }

        #expect(await eventually { isLookedAt })

        pager.tabs.openCards()
        #expect(await eventually { pager.tabs.phase == .cards })
        try await Task.sleep(for: .milliseconds(300))
        #expect(!isLookedAt)

        store.director?.set(.finished, of: tab.id)
        await store.director?.settle()
        try await Task.sleep(for: .milliseconds(300))
        #expect(store.tabsWithNews.contains { $0.id == tab.id })

        pager.tabs.leaveCards()
        #expect(await eventually { pager.tabs.phase == .page && isLookedAt })
        #expect(await eventually { !store.tabsWithNews.contains { $0.id == tab.id } })
    }

    /// A question that was looked at is told no more, and still waits: the number on the icon counts
    /// it as the app is left, and until it is answered.
    @Test func aQuestionThatWasSeenIsCountedUntilItIsAnswered() async throws {
        let notifications = try #require(store.played?.notifications)
        let screen = try open(TabPager(tab.id))

        defer { screen.close() }

        store.turnNotifications(on: true)
        #expect(await eventually { isLookedAt && notifications.numbers.last != nil })

        let others = store.machines.flatMap { $0.workspaces ?? [] }.flatMap(\.tabs).count { $0.id != tab.id && $0.signal == .needsYou }

        store.director?.set(.needsYou, of: tab.id)
        await store.director?.settle()
        #expect(isLookedAt)
        store.resignedActive()
        store.enteredBackground()
        #expect(await eventually { notifications.numbers.last == others + 1 })

        store.becameActive()
        store.director?.set(.working, of: tab.id)
        await store.director?.settle()
        store.enteredBackground()
        #expect(await eventually { notifications.numbers.last == others })
        store.becameActive()
    }

    /// While the title is swiped the tab stays the one that is looked at, until the finger lifts
    /// and another is on its way; then that one is, once it is painted.
    @Test func aTabThatIsSwipedAwayIsNotLookedAt() async throws {
        let pager = TabPager(tab.id)
        let screen = try open(pager)
        let tabs = try #require(store.workspace(tab.workspace)?.tabs.map(\.id))

        defer { screen.close() }

        #expect(await eventually { isLookedAt && pager.width > 0 })
        pager.move(to: -60, among: tabs, canMakeTabs: true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(isLookedAt)

        pager.lift(distance: -pager.width * 0.8, speed: 0, makeTab: { nil }, leaving: {})
        #expect(await eventually { !isLookedAt })
        #expect(await eventually { !pager.isTurning && store.state.watched == tabs[1] })
    }

    /// Not for a moment either, as the next tab takes its place: what finished on the way stays
    /// news.
    @Test func whatFinishesInATabThatIsSwipedAwayStaysNews() async throws {
        let pager = TabPager(tab.id)
        let screen = try open(pager)
        let tabs = try #require(store.workspace(tab.workspace)?.tabs.map(\.id))

        defer { screen.close() }

        #expect(await eventually { isLookedAt && pager.width > 0 })
        pager.move(to: -60, among: tabs, canMakeTabs: true)
        pager.lift(distance: -pager.width * 0.8, speed: 0, makeTab: { nil }, leaving: {})
        #expect(await eventually { !isLookedAt })
        store.director?.set(.finished, of: tab.id)
        #expect(await eventually { store.tabsWithNews.contains { $0.id == tab.id } })
        #expect(pager.isTurning)

        #expect(await eventually { !pager.isTurning && store.state.watched == tabs[1] })
        #expect(store.tabsWithNews.contains { $0.id == tab.id })
    }

    // MARK: Sheets that go with their screen

    enum Sheet: CaseIterable {
        case workspace
        case icon
        case message
    }

    @Observable
    final class Replacing {
        var beginnings = 0
        var isUp = false
    }

    /// The list or an open tab with one of its sheets, as `RootScreen` has it: made anew for a
    /// notification, whatever is open.
    private struct Screens: View {
        @Bindable var replacing: Replacing
        let sheet: Sheet
        let workspace: Workspace

        var body: some View {
            ZStack {
                Presenter(replacing: replacing, sheet: sheet, workspace: workspace)
                    .id(replacing.beginnings)
            }
            .modifier(FailureAlert())
        }
    }

    private struct Presenter: View {
        let replacing: Replacing
        let sheet: Sheet
        let workspace: Workspace

        @State private var isUp = false

        var body: some View {
            NavigationStack {
                Text("Screen")
                    .sheet(isPresented: $isUp) {
                        switch sheet {
                        case .workspace: WorkspaceSheet(workspace: workspace)
                        case .icon: WorkspaceIconSheet(chosen: nil, color: .accentColor) { _ in }
                        case .message: AddToMessageSheet(room: 10) { _ in }
                        }
                    }
            }
            .onChange(of: replacing.isUp) { isUp = replacing.isUp }
        }
    }

    private var isUnderASheet: Bool {
        store.state.push.taps.isUnderASheet
    }

    /// A sheet whose screen goes is counted no more: no tab would be looked at any more else.
    @Test(arguments: Sheet.allCases)
    func aSheetThatGoesWithItsScreenIsGone(sheet: Sheet) async throws {
        let replacing = Replacing()
        let workspace = try #require(store.workspace(tab.workspace))
        let screen = try HostedScreen(Screens(replacing: replacing, sheet: sheet, workspace: workspace).environment(store))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(300))
        replacing.isUp = true
        #expect(await eventually { screen.presented != nil && isUnderASheet })
        try await Task.sleep(for: .milliseconds(600))

        replacing.beginnings += 1
        #expect(await eventually(within: .seconds(5)) { screen.presented == nil })
        #expect(await eventually(within: .seconds(5)) { !isUnderASheet })
    }

    /// Replaced while the sheet is still on its way up.
    @Test func aSheetThatGoesBeforeItIsThereIsGone() async throws {
        let replacing = Replacing()
        let workspace = try #require(store.workspace(tab.workspace))
        let screen = try HostedScreen(Screens(replacing: replacing, sheet: .workspace, workspace: workspace).environment(store))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(300))

        for wait in [0, 60, 200, 400] {
            replacing.isUp = true
            try await Task.sleep(for: .milliseconds(wait))
            replacing.isUp = false
            replacing.beginnings += 1
            try await Task.sleep(for: .milliseconds(900))
            #expect(!isUnderASheet, "replaced after \(wait) ms")
        }
    }

    /// The camera lies over the sheet it was opened from: the sheet is still open.
    @Test func aSheetUnderACoverStillCounts() async throws {
        let screen = try HostedScreen(CoveredSheet().modifier(FailureAlert()).environment(store))

        defer { screen.close() }

        #expect(await eventually { screen.presented?.presentingViewController?.presentingViewController != nil })
        try await Task.sleep(for: .milliseconds(800))
        #expect(isUnderASheet)
    }

    private struct CoveredSheet: View {
        @State private var isCovered = false

        var body: some View {
            Text("Screen")
                .sheet(isPresented: .constant(true)) {
                    Text("Sheet")
                        .fullScreenCover(isPresented: $isCovered) { Text("Camera") }
                        .task {
                            try? await Task.sleep(for: .milliseconds(700))
                            isCovered = true
                        }
                        .holdsFailures()
                }
        }
    }
}
