//
//  WorkspacePromptsTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// When closing a workspace asks first.
@MainActor
struct WorkspacePromptsTests {
    private let store = ZuttoStore.preview([PreviewMachine("Studio", items: [
        .workspace("Shop", tabs: [PreviewTab("zsh"), PreviewTab("make", running: .program("make"))]),
        .workspace("Done", tabs: [PreviewTab("old", named: true, ended: .shellEnded)]),
        .workspace("Idle", tabs: [PreviewTab("zsh", running: .prompt), PreviewTab("bash", running: .prompt)]),
    ])])

    @Test func closingAsksWhileAProgramRuns() throws {
        var prompts = WorkspacePrompts()

        prompts.close(try store.workspace(called: "Shop"), in: store)

        #expect(prompts.closing?.tabs.count == 2)
        #expect(store.topLevel == ["Shop", "Done", "Idle"])
    }

    @Test func workspaceWithNothingToLoseClosesWithoutAQuestion() throws {
        var prompts = WorkspacePrompts()

        // Its tabs have ended.
        prompts.close(try store.workspace(called: "Done"), in: store)

        #expect(prompts.closing == nil)
        #expect(store.topLevel == ["Shop", "Idle"])

        // Its shells wait at their prompts.
        prompts.close(try store.workspace(called: "Idle"), in: store)

        #expect(prompts.closing == nil)
        #expect(store.topLevel == ["Shop"])
    }

    /// The button is one tap from the row while the list is edited.
    @Test func closingWhileTheListIsEditedAlwaysAsks() throws {
        var prompts = WorkspacePrompts()

        prompts.askToClose(try store.workspace(called: "Done"), in: store)

        #expect(prompts.closing?.tabs.count == 1)
        #expect(store.topLevel == ["Shop", "Done", "Idle"])
    }
}
