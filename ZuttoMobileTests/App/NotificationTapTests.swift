//
//  NotificationTapTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// The first screen as the person taps a notification, whatever is open.
@MainActor
@Suite(.timeLimit(.minutes(3)), .serialized)
struct NotificationTapTests {
    private let store: ZuttoStore

    init() async {
        store = ZuttoStore.preview(.notifications)
        await store.director?.settle()
        store.turnNotifications(on: true)
        await store.director?.settle()
    }

    private func root(sheet: MachineSheet? = nil) -> some View {
        RootScreen(sheet: sheet)
            .environment(store)
            .environment(TerminalPictures())
            .environment(MessageDrafts(store.messages))
    }

    private func tab(_ index: Int) -> WorkspaceTab {
        store.machines[0].workspaces!.flatMap(\.tabs)[index]
    }

    private var openTab: WorkspaceTab.ID? {
        store.state.tab.open?.id
    }

    @Test func aTapOpensItsTabAndAnotherTapAnother() async throws {
        let screen = try HostedScreen(root())

        defer { screen.close() }

        store.director?.tapNotification(about: tab(0).id)
        #expect(await eventually { openTab == tab(0).id })
        #expect(store.notificationTarget == nil)

        store.director?.tapNotification(about: tab(1).id)
        #expect(await eventually { openTab == tab(1).id })

        // The one that is open already: it still is, and takes what is typed.
        store.director?.tapNotification(about: tab(1).id)
        try await Task.sleep(for: .seconds(1))
        #expect(await eventually { openTab == tab(1).id && store.terminal(for: tab(1).id).takesInput })
    }

    /// What was typed for a new machine is not lost with its sheet.
    @Test func aSheetClosesAndTheFormIsKept() async throws {
        let screen = try HostedScreen(root(sheet: .add(.newMachine)))
        var typed = MachineDraft.newMachine

        defer { screen.close() }

        #expect(await eventually { screen.presented?.viewIfLoaded?.window != nil })

        typed.host = "attic.local"
        store.newMachineForm = typed
        store.director?.tapNotification(about: tab(0).id)

        #expect(await eventually { screen.presented == nil && openTab == tab(0).id })
        try await Task.sleep(for: .seconds(1))
        #expect(screen.presented == nil)
        #expect(store.newMachineForm?.host == "attic.local")
    }

    @Test func aTabThatWasClosedIsSaidToBeInPlaceOfASheet() async throws {
        let screen = try HostedScreen(root(sheet: .about))

        defer { screen.close() }

        #expect(await eventually { screen.presented?.viewIfLoaded?.window != nil })
        store.director?.tapNotification(about: WorkspaceTab.ID(machine: store.machines[0].id, session: UUID().uuidString))

        #expect(await eventually { (screen.presented as? UIAlertController)?.title == "This Tab Was Closed" })
        #expect((screen.presented as? UIAlertController)?.message == "It is no longer on the machine.")
        #expect(openTab == nil)
    }

    /// The app's screens as they are over the demo or the person's own machines.
    private struct Shown: View {
        let shown: ShownStore

        var body: some View {
            RootScreen()
                .id(ObjectIdentifier(shown.shown.store))
                .environment(shown.shown.store)
                .environment(shown.shown.pictures)
                .environment(shown.shown.drafts)
                .environment(shown)
        }
    }

    /// The message is about a machine of the person's own, so the demo is left for it, as the
    /// app's delegate does.
    @Test func theDemoGivesWay() async throws {
        let shown = ShownStore(own: .init(store: store, pictures: TerminalPictures(), drafts: MessageDrafts(store.messages)))

        shown.tryDemo()

        let screen = try HostedScreen(Shown(shown: shown))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(500))
        #expect(openTab == nil)

        shown.leaveDemo()
        store.director?.tapNotification(about: tab(0).id)
        #expect(await eventually { openTab == tab(0).id })
    }

    /// It is known only once the machine is reached.
    @Test func aTabOfAMachineThatIsNotReachedIsOpenedAndMayTurnOutToBeClosed() async throws {
        let screen = try HostedScreen(root())
        let laptop = store.machines[1]
        let gone = WorkspaceTab.ID(machine: laptop.id, session: UUID().uuidString)

        defer { screen.close() }

        store.director?.tapNotification(about: gone)
        #expect(await eventually { openTab == gone })
        #expect(screen.presented == nil)

        store.director?.set(.connected, of: laptop.id)
        store.tryAgain(laptop.id)
        #expect(await eventually { (screen.presented as? UIAlertController)?.title == "This Tab Was Closed" })
        #expect(await eventually { openTab == nil })
    }
}
