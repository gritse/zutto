//
//  NotificationTapTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
import UserNotifications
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

        // The screens before are gone for the engine too: one that stayed would have its session
        // once this one is closed.
        #expect(store.state.tab.surfaces.map(\.tab) == [tab(1).id])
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

    private func shownStore() -> ShownStore {
        ShownStore(own: .init(store: store, pictures: TerminalPictures(), drafts: MessageDrafts(store.messages)))
    }

    /// The message is about a machine of the person's own, so the demo is left for it.
    @Test func theDemoGivesWay() async throws {
        let shown = shownStore()

        shown.tryDemo()

        let screen = try HostedScreen(Shown(shown: shown))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(500))
        #expect(shown.shown.store.isDemo)

        try shown.tapped(notification: #require(store.played?.notification(about: tab(0).id)), from: .now)
        #expect(shown.shown.store === store)
        #expect(await eventually { openTab == tab(0).id })
    }

    /// What the system tells the app's delegate reaches the person's own store, also over the
    /// demo, and a made-up store is told nothing.
    @Test func theDelegateHandsOnWhatItHears() async throws {
        let delegate = AppDelegate()
        let payload = try #require(store.played?.notification(about: tab(0).id))

        #expect(delegate.shown == nil, "the tests run on made-up machines")
        #expect(delegate.options(for: payload) == [])

        let shown = shownStore()

        shown.tryDemo()
        delegate.shown = shown
        #expect(delegate.options(for: payload) == [.banner, .list])

        // Apple gives another token.
        store.send(.push(.token("ab01")))
        delegate.application(.shared, didRegisterForRemoteNotificationsWithDeviceToken: Data([0xCD, 0x02]))
        #expect(store.state.push.token == "cd02")

        // With a token a refusal keeps nothing from coming.
        delegate.application(.shared, didFailToRegisterForRemoteNotificationsWithError: CancellationError())
        #expect(store.state.push.token == "cd02")
        #expect(store.notifications.problem != .appleSilent)
    }

    /// The person taps twice, and the sheet that the first tap closes is still on its way out.
    @Test func twoTapsAtOnceKeepTheForm() async throws {
        let screen = try HostedScreen(root(sheet: .add(.newMachine)))
        var typed = MachineDraft.newMachine

        defer { screen.close() }

        #expect(await eventually { screen.presented?.viewIfLoaded?.window != nil })

        typed.host = "attic.local"
        store.newMachineForm = typed
        store.director?.tapNotification(about: tab(0).id)
        try await Task.sleep(for: .milliseconds(100))
        store.director?.tapNotification(about: tab(1).id)

        #expect(await eventually { openTab == tab(1).id })
        #expect(await eventually { screen.presented == nil })
        try await Task.sleep(for: .seconds(1))
        #expect(store.newMachineForm?.host == "attic.local")
    }

    /// The list goes with its last machine. The one that comes with the next machine does not
    /// open what a notification led to long ago.
    @Test func aListThatComesBackBeginsWithTheList() async throws {
        let screen = try HostedScreen(root())
        let first = tab(0).id

        defer { screen.close() }

        store.director?.tapNotification(about: first)
        #expect(await eventually { openTab == first })

        for machine in store.machines {
            store.remove(machine.id)
        }

        #expect(await eventually { store.showsWelcome })
        #expect(await eventually(within: .seconds(5)) { openTab == nil })

        let id = try #require(store.add(.sample.named))

        #expect(await eventually { store.machine(id)?.hostKeyQuestion != nil })
        store.trust(try #require(store.machine(id)?.hostKeyQuestion))
        #expect(await eventually { !store.showsWelcome })
        try await Task.sleep(for: .seconds(1))
        #expect(openTab == nil)
        #expect(screen.presented == nil)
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
