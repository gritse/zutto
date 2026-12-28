//
//  FailureAlertTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// The notice of a change that failed, while something else is open.
@MainActor
@Suite(.timeLimit(.minutes(2)), .serialized)
struct FailureAlertTests {
    private let store = ZuttoStore.preview()

    /// Another change fails, as one that was made minutes ago.
    private func fail() async throws {
        store.director?.refuseNextChange(saying: "no")
        store.rename(try store.workspace(called: "Infra").id, to: "Other")
        await store.director?.settle()

        #expect(store.failedChanges != nil)
    }

    @Test func itIsSaidAtOnceWhileNothingIsOpen() async throws {
        let screen = try HostedScreen(root())

        defer { screen.close() }

        try await fail()

        #expect(await eventually { screen.presented is UIAlertController })
    }

    @Test func aMachineThatIsTypedStaysAndTheNoticeComesAfterIt() async throws {
        try await staysOpen(HostedScreen(root(sheet: .add(.newMachine))))
    }

    @Test func theSheetOfAWorkspaceStaysAndTheNoticeComesAfterIt() async throws {
        var prompts = WorkspacePrompts()

        prompts.isEditing = true
        try await staysOpen(HostedScreen(asking(prompts)))
    }

    @Test func aNameThatIsTypedStaysAndTheNoticeComesAfterIt() async throws {
        var prompts = WorkspacePrompts()

        prompts.isNamingFolder = true
        try await staysOpen(HostedScreen(asking(prompts)))
    }

    private func staysOpen(_ screen: HostedScreen) async throws {
        defer { screen.close() }

        #expect(await eventually { screen.presented != nil })

        let open = try #require(screen.presented)

        // The system presents nothing while a sheet is on its way.
        #expect(await eventually { !open.isBeingPresented })
        try await fail()

        // Nothing happens: there is nothing to wait for.
        try await Task.sleep(for: .seconds(2))

        #expect(screen.presented === open)
        #expect(!open.isBeingDismissed)
        #expect(store.failedChanges != nil)

        open.dismiss(animated: true)

        #expect(await eventually { screen.presented is UIAlertController && screen.presented !== open })
        #expect(store.failedChanges != nil)
    }

    private func root(sheet: MachineSheet? = nil) -> some View {
        RootScreen(sheet: sheet)
            .environment(store)
            .environment(TerminalPictures())
            .environment(MessageDrafts(store.messages))
    }

    private func asking(_ prompts: WorkspacePrompts) -> some View {
        Asking(workspace: store.machines[0].workspaces![0], prompts: prompts)
            .modifier(FailureAlert())
            .environment(store)
    }

    /// A row that asks something from the start.
    private struct Asking: View {
        let workspace: Workspace

        @State var prompts: WorkspacePrompts

        var body: some View {
            Text("Row")
                .modifier(WorkspaceQuestions(workspace: workspace, prompts: $prompts))
        }
    }
}
