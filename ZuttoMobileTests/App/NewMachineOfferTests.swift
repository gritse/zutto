//
//  NewMachineOfferTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// The form of a new machine that the last run left.
@MainActor
@Suite(.timeLimit(.minutes(2)), .serialized)
struct NewMachineOfferTests {
    private func root(of store: ZuttoStore, sheet: MachineSheet? = nil) -> some View {
        RootScreen(sheet: sheet)
            .environment(store)
            .environment(TerminalPictures())
            .environment(MessageDrafts(store.messages))
    }

    /// The phone was locked as the app started, and hands it out only now.
    @Test func aFormThatIsReadLateIsOffered() async throws {
        let store = ZuttoStore.preview()
        let screen = try HostedScreen(root(of: store))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(300))
        #expect(screen.presented == nil)

        store.newMachineForm = .sample

        #expect(await eventually { screen.presented != nil })
        #expect(store.newMachineForm == .sample)
    }

    /// Nothing could be added, and the person has to read the notice.
    @Test func noFormIsOfferedOverTheNoticeOfAListThatCannotBeRead() async throws {
        let store = ZuttoStore.preview(.unreadableList)

        store.newMachineForm = .sample

        let screen = try HostedScreen(root(of: store))

        defer { screen.close() }

        try await Task.sleep(for: .milliseconds(700))
        #expect(screen.presented == nil)

        store.startOver()

        #expect(await eventually { screen.presented != nil })
        #expect(store.newMachineForm == .sample)
    }

    @Test func anotherSheetThatIsClosedForgetsNoForm() async throws {
        let store = ZuttoStore.preview()
        let screen = try HostedScreen(root(of: store, sheet: .edit(try #require(store.machines.first))))

        defer { screen.close() }

        #expect(await eventually { screen.presented != nil })

        let edited = try #require(screen.presented)

        store.newMachineForm = .sample
        edited.dismiss(animated: false)

        #expect(await eventually { screen.presented != nil && screen.presented !== edited })
        #expect(store.newMachineForm == .sample)

        // Its own sheet does.
        screen.presented?.dismiss(animated: false)
        #expect(await eventually { store.newMachineForm == nil })
    }
}
