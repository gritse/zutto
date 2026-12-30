//
//  ClipboardStoreTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// A program's clipboard question through the window's store, from what its view
/// reports to what is typed into its tab, with a pasteboard of the test's own.
@MainActor
struct ClipboardStoreTests {
    private let sessions = FakeTerminalSessions()
    private let sounds = FakeSoundPlayer()
    private let pasteboard = NSPasteboard.withUniqueName()

    private func makeStore(_ values: [String: [String]] = [:]) -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: .inAppView(values)),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: sounds,
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil,
            clipboard: pasteboard
        )

        store.appear()

        return store
    }

    private func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private var typed: [String] {
        sessions.calls.compactMap { call in
            if case .type(_, let text) = call { text } else { nil }
        }
    }

    @Test func readAllowedBySettingsIsAnsweredWithTheClipboardAtOnce() {
        let store = makeStore(["clipboard-read": ["allow"]])

        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(typed == [ClipboardReply.with("hello")])
        #expect(store.state.clipboardQuestion == nil)
    }

    @Test func readDeniedBySettingsIsAnsweredEmpty() {
        let store = makeStore(["clipboard-read": ["deny"]])

        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(typed == [ClipboardReply.empty()])
        #expect(store.state.clipboardQuestion == nil)
    }

    @Test func readInTheShownTabShowsTheClipboardAndSendsWhatWasShown() {
        let store = makeStore()

        copy("shown")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(store.state.clipboardQuestion?.text == "shown")
        #expect(typed.isEmpty)

        copy("later")
        store.send(.clipboard(.answered(tabID(1, 1), number: 1, .allow)))

        #expect(typed == [ClipboardReply.with("shown")])
        #expect(sessions.calls.last == .focus(tabID(1, 1)))
    }

    @Test func readOfAClipboardWithoutTextIsAnsweredEmptyWithNoSheet() {
        let store = makeStore()

        pasteboard.clearContents()
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(store.state.clipboardQuestion == nil)
        #expect(typed == [ClipboardReply.empty()])
    }

    @Test func hiddenTabThatAsksIsHeardAndAsksOnceShown() {
        let store = makeStore()

        store.perform(.newTab)
        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(sounds.played == [.bundled("attention-needs-input")])
        #expect(store.state.workspaces[0].tabs[0].attention == .needsInput)
        #expect(store.state.clipboardQuestion == nil)

        copy("now")
        store.send(.tabs(.goToTab(1), in: 1))

        #expect(store.state.clipboardQuestion?.text == "now")
    }

    @Test func writeThatAsksWritesOnceAllowed() {
        let store = makeStore(["clipboard-write": ["ask"]])

        copy("before")
        sessions.onClipboardAsked(tabID(1, 1), .write("after"))

        #expect(store.state.clipboardQuestion?.text == "after")
        #expect(pasteboard.string(forType: .string) == "before")

        store.send(.clipboard(.answered(tabID(1, 1), number: 1, .allow)))

        #expect(pasteboard.string(forType: .string) == "after")
        #expect(typed.isEmpty)
    }

    @Test func writeAllowedByDefaultIsWrittenAtOnce() {
        let store = makeStore()

        sessions.onClipboardAsked(tabID(1, 1), .write("after"))

        #expect(pasteboard.string(forType: .string) == "after")
        #expect(store.state.clipboardQuestion == nil)
    }

    // MARK: The sheet

    @Test func sheetShowsTheShownTabsQuestionAndItsLabel() {
        let store = makeStore()

        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(store.clipboardSheet?.id == ClipboardSheetItem.ID(tab: tabID(1, 1), number: 1))
        #expect(store.clipboardSheet?.shownText == "hello")
        #expect(store.clipboardSheet?.machine == nil)
    }

    @Test func sheetDismissedDeniesWhatItAsked() {
        let store = makeStore()

        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))
        store.clipboardSheet = nil

        #expect(typed == [ClipboardReply.empty()])
        #expect(store.clipboardSheet == nil)
    }

    @Test func hiddenTabsSheetComesWhenItIsShown() {
        let store = makeStore()

        store.perform(.newTab)
        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        #expect(store.clipboardSheet == nil)

        store.send(.tabs(.goToTab(1), in: 1))

        #expect(store.clipboardSheet?.tab == tabID(1, 1))
    }

    @Test func twoReadsWhileHiddenAreOneSheetAndOneReply() {
        let store = makeStore()

        store.perform(.newTab)
        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))
        store.send(.tabs(.goToTab(1), in: 1))

        #expect(store.clipboardSheet?.number == 1)

        store.send(.clipboard(.answered(tabID(1, 1), number: 1, .allow)))

        #expect(typed == [ClipboardReply.with("hello")])
        #expect(store.clipboardSheet == nil)
    }

    // MARK: A program that gave up, or asks again and again

    @Test func allowAfterTheProgramGaveUpTypesNothingAtThePrompt() {
        let store = makeStore()

        sessions.foregrounds[tabID(1, 1)] = .program(42)
        copy("echo INJECTED")
        sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))

        sessions.foregrounds[tabID(1, 1)] = .shell
        store.send(.clipboard(.answered(tabID(1, 1), number: 1, .allow)))

        #expect(typed.isEmpty)
        #expect(store.clipboardSheet == nil)
    }

    @Test func programThatAsksAgainAndAgainGetsOneSheetAndAfterADenyIsRefusedQuietly() {
        let store = makeStore()

        copy("hello")

        for _ in 1...3 {
            sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))
        }

        #expect(store.clipboardSheet?.number == 1)
        #expect(typed.isEmpty)

        store.clipboardSheet = nil

        for _ in 1...3 {
            sessions.onClipboardAsked(tabID(1, 1), .read(selection: "c"))
        }

        #expect(typed == Array(repeating: ClipboardReply.empty(), count: 4))
        #expect(store.clipboardSheet == nil)
        #expect(sounds.played.count == 1)
    }
}
