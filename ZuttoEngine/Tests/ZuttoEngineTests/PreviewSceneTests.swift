//
//  PreviewSceneTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// Every scene of the made-up data shows what it is called after, in its first
/// picture: what a designer opens it for is there before anything is waited for.
///
/// One at a time: a made-up store's handlers settle over many turns of the main
/// actor, and many of them at once would keep it from the tests that wait by the
/// system's time.
@MainActor
@Suite(.serialized)
struct PreviewSceneTests {
    private static func kind(of machine: Machine?) -> Trouble.Kind? {
        if case .troubled(let trouble) = machine?.standing {
            return trouble.kind
        }

        return nil
    }

    private static func tabs(of store: ZuttoStore) -> [WorkspaceTab] {
        store.machines.flatMap { $0.workspaces ?? [] }.flatMap(\.tabs)
    }

    /// The scenes are all here: a scene that is added has a test, or this fails.
    @Test
    func everySceneHasItsTest() {
        #expect(PreviewScene.allCases.count == 23)
    }

    @Test
    func everydayHasMachinesOfEveryStandingFoldersAndEverySignal() throws {
        let store = ZuttoStore.preview()
        let workshop = try #require(store.machines.first)

        #expect(store.machines.map(\.name) == ["Workshop", "Mac Studio", "Old Laptop"])
        #expect(workshop.standing == .connected)
        #expect(workshop.takesChanges)
        #expect(store.machines[1].standing == .connecting(.reaching))
        #expect(store.machines[1].items == nil)
        #expect(Self.kind(of: store.machines[2]) == .noAnswer)
        #expect(store.machines[2].items?.isEmpty == false)
        #expect(store.machines[2].endsAtLogout)

        // Folders in folders, and a workspace nobody named.
        let folders = try #require(workshop.items).compactMap { item -> WorkspaceFolder? in
            if case .folder(let folder) = item {
                return folder
            }

            return nil
        }

        #expect(folders.map(\.name) == ["Clients"])
        #expect(folders.first?.items.contains { if case .folder = $0 { true } else { false } } == true)
        #expect(workshop.workspaces?.contains { $0.name == nil } == true)
        #expect(workshop.workspaces?.contains { $0.icon != nil && $0.color != nil } == true)

        // Every signal, and a tab that reports none, one that ended, and Claude Code.
        let tabs = Self.tabs(of: store)

        #expect(Set(tabs.compactMap(\.signal)) == Set(TabSignal.allCases))
        #expect(tabs.contains { $0.signal == nil })
        #expect(tabs.contains { $0.phase == .ended(.lost) })
        #expect(tabs.contains { $0.runsClaudeCode })
        #expect(tabs.contains { $0.signalSince != nil })
        #expect(store.tabsWithNews.map(\.signal) == [.needsYou, .failed, .finished])
        #expect(store.counts.tabs == 9)
        #expect(store.storage == .ready)
        #expect(store.failedChanges == nil)
    }

    /// Turned on, each of the four stands as the screen is to show it, and the first sends the
    /// message it is asked for.
    @Test
    func notificationsHasAMachineOfEachKind() async throws {
        let store = ZuttoStore.preview(.notifications)

        #expect(!store.notifications.isOn)
        #expect(store.notifications.canChange)
        #expect(store.notifications.machines.isEmpty)

        await store.director?.settle()
        store.turnNotifications(on: true)

        #expect(await eventually { store.notifications.machines.map(\.state) == [.on, .atNextConnection, .tooOld, .serverNotReached] })
        #expect(store.notifications.problem == nil)
        #expect(store.notifications.machines.map(\.name) == ["Studio", "Laptop", "Workshop", "Attic"])
        #expect(store.notifications.machines.map(\.canTest) == [true, false, false, true])

        store.testNotifications(from: store.machines[0].id)
        #expect(store.notifications.machines[0].test == .sending)
        #expect(!store.notifications.machines[0].canTest)
        #expect(await eventually { store.notifications.machines[0].test == .arrived })
        #expect(store.notifications.machines[0].canTest)

        store.testNotifications(from: store.machines[3].id)
        #expect(await eventually { store.notifications.machines[3].test == .notSent(said: nil) })

        store.turnNotifications(on: false)
        #expect(store.notifications == Notifications())
    }

    @Test
    func notificationTappedLeadsToItsTab() async throws {
        let store = ZuttoStore.preview(.notificationTapped)
        let tab = try #require(store.tabsWithNews.first).id

        #expect(await eventually { store.notificationTarget == .tab(tab) })
        store.showedNotificationTarget()
        #expect(store.notificationTarget == nil)
    }

    @Test
    func notificationsDeniedSaysSo() async {
        let store = ZuttoStore.preview(.notificationsDenied)

        store.turnNotifications(on: true)

        #expect(await eventually { store.notifications.problem == .denied })
        #expect(store.notifications.isOn)
    }

    @Test
    func firstLaunchHasNoMachineAndAKeyToCopy() {
        let store = ZuttoStore.preview(.firstLaunch)

        #expect(store.machines.isEmpty)

        guard case .ready(let line) = store.phoneKey else {
            Issue.record("the phone's key is \(store.phoneKey)")

            return
        }

        #expect(line.hasPrefix("ecdsa-sha2-nistp256 "))
    }

    @Test
    func oneMachineStandsAsItsSceneSays() {
        #expect(ZuttoStore.preview(.connecting).machines.first?.standing == .connecting(.reaching))
        #expect(Self.kind(of: ZuttoStore.preview(.loginRefused).machines.first) == .loginRefused)
        #expect(Self.kind(of: ZuttoStore.preview(.olderZutto).machines.first) == .agentTooOld)

        let notReached = ZuttoStore.preview(.notReached).machines.first

        #expect(Self.kind(of: notReached) == .noAnswer)
        #expect(notReached?.items?.isEmpty == false)
        #expect(notReached?.takesChanges == false)

        let quiet = ZuttoStore.preview(.quiet)

        #expect(quiet.machines.first?.standing == .connected)
        #expect(Self.tabs(of: quiet).isEmpty == false)
        #expect(Self.tabs(of: quiet).allSatisfy { $0.signal == nil })
        #expect(quiet.tabsWithNews.isEmpty)

        let empty = ZuttoStore.preview(.noWorkspaces).machines.first

        #expect(empty?.standing == .connected)
        #expect(empty?.items?.isEmpty == true)
    }

    @Test
    func aHostKeyIsAskedAboutOrReadsAsChanged() {
        let unknown = ZuttoStore.preview(.hostKeyUnknown).machines.first

        #expect(Self.kind(of: unknown) == .hostKeyUnknown)
        #expect(unknown?.hostKeyQuestion != nil)
        #expect(unknown?.hostKey == nil)
        #expect(unknown?.hostKeyQuestion?.shown.fingerprint.hasPrefix("SHA256:") == true)

        let changed = ZuttoStore.preview(.hostKeyChanged).machines.first

        #expect(Self.kind(of: changed) == .hostKeyChanged)
        #expect(changed?.hostKeyQuestion == nil)
        #expect(changed?.changedHostKey != nil)
        #expect(changed?.hostKey != nil)
        #expect(changed?.changedHostKey != changed?.hostKey)
    }

    @Test
    func troublesHasAMachineForEachKindOneThatEndsAtLogoutAndOneThatUpdates() {
        let store = ZuttoStore.preview(.troubles)

        for kind in Trouble.Kind.allCases {
            let machine = store.machines.first { $0.name == kind.rawValue }

            #expect(Self.kind(of: machine) == kind, "the machine called \(kind.rawValue) stands as \(String(describing: machine?.standing))")
        }

        #expect(store.machines.last?.standing == .updating)
        #expect(store.machines.first { $0.name == "endsAtLogout" }.map { $0.endsAtLogout && $0.standing == .connected } == true)
        #expect(store.machines.count == Trouble.Kind.allCases.count + 2)
    }

    @Test
    func crowdedHasTenMachinesOfThirtyTabs() {
        let store = ZuttoStore.preview(.crowded)

        #expect(store.machines.count == 10)
        #expect(store.machines.allSatisfy { $0.counts.tabs == 30 && $0.standing == .connected })
        #expect(store.counts.tabs == 300)
    }

    @Test
    func longNamesHasLongNamesEmojiAndRightToLeft() {
        let store = ZuttoStore.preview(.longNames)
        let workspaces = store.machines.flatMap { $0.workspaces ?? [] }
        let names = store.machines.map(\.name) + workspaces.map(\.label) + Self.tabs(of: store).map(\.label)

        #expect(names.contains { $0.count > 80 })
        #expect(names.contains { $0.unicodeScalars.contains { $0.properties.isEmojiPresentation } })

        // Arabic and Hebrew letters.
        #expect(names.contains { $0.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } })
        #expect(names.contains { $0.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) } })
    }

    @Test
    func needsYouHasTabsThatNeedThePersonOnTwoMachines() {
        let store = ZuttoStore.preview(.needsYou)
        let needing = store.tabsWithNews.filter { $0.signal == .needsYou }

        #expect(needing.count == 3)
        #expect(Set(needing.map(\.id.machine)).count == 2)
        #expect(needing.allSatisfy { $0.signalSince != nil })
        #expect(store.counts[.needsYou] == 3)
        #expect(store.tabsWithNews.first?.signal == .needsYou)
    }

    @Test
    func failedChangeHasANoticeAndAnotherBehindIt() {
        let store = ZuttoStore.preview(.failedChange)
        let first = store.failedChanges?.changes

        #expect(first?.map(\.what) == [.newTab])
        #expect(first?.first?.why == .refused(said: "a catalog has at most 256 sessions"))

        // The tab that was refused is not in the list.
        #expect(store.machines.first?.counts.tabs == 9)

        store.failedChanges = nil

        #expect(store.failedChanges?.changes.map(\.what) == [.rename])
        #expect(store.failedChanges?.changes.first?.why == .notConnected)

        store.failedChanges = nil

        #expect(store.failedChanges == nil)
    }

    @Test
    func unreadableListShowsNothingUntilThePersonStartsOver() {
        let store = ZuttoStore.preview(.unreadableList)

        #expect(store.storage == .unreadable(isFromANewerApp: false))
        #expect(store.machines.isEmpty)

        store.startOver()

        #expect(store.storage == .ready)
        #expect(store.machines.isEmpty)
    }

    @Test
    func refusingRefusesEveryChange() async throws {
        let store = ZuttoStore.preview(.refusing)
        let workspace = try #require(store.machines.first?.workspaces?.first)

        for _ in 1...2 {
            let tab = try #require(workspace.tabs.last)

            store.close(try #require(store.closingQuestion(for: tab.id)))
            #expect(await eventually { store.failedChanges != nil })
            #expect(store.failedChanges?.changes.map(\.what) == [.close])
            #expect(workspace.tabs.last?.id == tab.id)
            store.failedChanges = nil
        }
    }

    @Test
    func notSavedHasTheEverydayMachinesAndSaysThatTheyAreNotKept() {
        let store = ZuttoStore.preview(.notSaved)

        #expect(store.storage == .notSaved)
        #expect(store.machines.map(\.name) == ["Workshop", "Mac Studio", "Old Laptop"])
    }

    @Test
    func keyUnusableHasNoKeyAndAMachineThatWaitsForOne() async {
        let store = ZuttoStore.preview(.keyUnusable)

        #expect(store.phoneKey == .unusable)
        #expect(Self.kind(of: store.machines.first) == .phoneKeyUnusable)

        // Another key is made for real, and the machine is asked.
        store.makeNewPhoneKey()

        #expect(await eventually { store.machines.first?.standing == .connected })

        if case .ready = store.phoneKey {} else {
            Issue.record("the phone's key is \(store.phoneKey)")
        }
    }

    /// A made-up store of values that is given a list it cannot read, or cannot
    /// write, says so.
    @Test
    func storageIsWhatItWasAskedToBe() {
        let machines = [PreviewMachine("Workshop")]

        #expect(ZuttoStore.preview(machines, storage: .notSaved).storage == .notSaved)
        #expect(ZuttoStore.preview(machines, storage: .notSaved).machines.count == 1)
        #expect(ZuttoStore.preview(machines, storage: .notReadableNow).storage == .notReadableNow)
        #expect(ZuttoStore.preview(machines, storage: .unreadable(isFromANewerApp: true)).storage == .unreadable(isFromANewerApp: true))
    }

    @Test
    func aMessageIsLeftInTheTabThatHasEnded() throws {
        let store = ZuttoStore.preview(.messageInEndedTab)
        let site = try #require(store.machines[0].workspaces?.first { $0.name == "Old site" })
        let tab = try #require(site.tabs.first)

        #expect(tab.phase == .ended(.lost))
        #expect(store.messages.inField(of: tab.id)?.text == "run the tests")
    }
}
