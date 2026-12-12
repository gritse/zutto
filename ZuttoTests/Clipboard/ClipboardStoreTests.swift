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
            sounds: sounds,
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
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
        sessions.onClipboardAsked(tabID(1, 1), .read)

        #expect(typed == [ClipboardReply.with("hello")])
        #expect(store.state.clipboardQuestion == nil)
    }

    @Test func readDeniedBySettingsIsAnsweredEmpty() {
        let store = makeStore(["clipboard-read": ["deny"]])

        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read)

        #expect(typed == [ClipboardReply.empty])
        #expect(store.state.clipboardQuestion == nil)
    }

    @Test func readInTheShownTabShowsTheClipboardAndSendsWhatWasShown() {
        let store = makeStore()

        copy("shown")
        sessions.onClipboardAsked(tabID(1, 1), .read)

        #expect(store.state.clipboardQuestion == ClipboardQuestion(number: 1, kind: .read, text: "shown"))
        #expect(typed.isEmpty)

        copy("later")
        store.send(.clipboard(.answered(tabID(1, 1), number: 1, .allow)))

        #expect(typed == [ClipboardReply.with("shown")])
        #expect(sessions.calls.last == .focus(tabID(1, 1)))
    }

    @Test func readOfAClipboardWithoutTextIsAnsweredEmptyWithNoSheet() {
        let store = makeStore()

        pasteboard.clearContents()
        sessions.onClipboardAsked(tabID(1, 1), .read)

        #expect(store.state.clipboardQuestion == nil)
        #expect(typed == [ClipboardReply.empty])
    }

    @Test func hiddenTabThatAsksIsHeardAndAsksOnceShown() {
        let store = makeStore()

        store.perform(.newTab)
        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read)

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

        #expect(store.state.clipboardQuestion == ClipboardQuestion(number: 1, kind: .write, text: "after"))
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
        sessions.onClipboardAsked(tabID(1, 1), .read)

        #expect(store.clipboardSheet?.id == ClipboardSheetItem.ID(tab: tabID(1, 1), number: 1))
        #expect(store.clipboardSheet?.shownText == "hello")
        #expect(store.clipboardSheet?.machine == nil)
    }

    @Test func sheetDismissedDeniesWhatItAsked() {
        let store = makeStore()

        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read)
        store.clipboardSheet = nil

        #expect(typed == [ClipboardReply.empty])
        #expect(store.clipboardSheet == nil)
    }

    @Test func hiddenTabsSheetComesWhenItIsShown() {
        let store = makeStore()

        store.perform(.newTab)
        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read)

        #expect(store.clipboardSheet == nil)

        store.send(.tabs(.goToTab(1), in: 1))

        #expect(store.clipboardSheet?.tab == tabID(1, 1))
    }

    @Test func twoReadsWhileHiddenAreOneSheetAndOneReply() {
        let store = makeStore()

        store.perform(.newTab)
        copy("hello")
        sessions.onClipboardAsked(tabID(1, 1), .read)
        sessions.onClipboardAsked(tabID(1, 1), .read)
        store.send(.tabs(.goToTab(1), in: 1))

        #expect(store.clipboardSheet?.number == 2)

        store.send(.clipboard(.answered(tabID(1, 1), number: 2, .allow)))

        #expect(typed == [ClipboardReply.with("hello")])
        #expect(store.clipboardSheet == nil)
    }
}
