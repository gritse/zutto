//
//  EditingListTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile

/// The list while it is edited, when the connection of its machine goes and comes back.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct EditingListTests {
    /// Rows that are made anew are taken from under the finger that drags one.
    @Test func rowsAreTheSameOnesWhenTheirMachineGoes() async throws {
        let store = ZuttoStore.preview([PreviewMachine("Studio", items: [
            .workspace("Shop", tabs: [PreviewTab("zsh")]),
            .workspace("Notes", tabs: [PreviewTab("zsh")]),
            .folder("Clients", [.workspace("Site", tabs: [PreviewTab("zsh")])]),
        ])])

        let screen = try HostedScreen(EditingList(isReached: { _ in true }, edit: { _ in }, add: {}).environment(store))

        defer { screen.close() }

        #expect(await eventually { rows(of: screen).count == 4 })

        let before = rows(of: screen)
        let machine = store.machines[0]

        store.director?.set(.troubled(Trouble(.noAnswer)), of: machine.id)

        #expect(await eventually { !machine.takesChanges })

        // Long enough for the list to have drawn it.
        try await Task.sleep(for: .seconds(1))

        #expect(rows(of: screen) == before)
    }

    /// A machine whose list is not known yet was called empty.
    @Test func aListThatIsNotKnownIsNotCalledEmpty() async throws {
        func rows(for standing: Standing, items: [PreviewItem]?) async throws -> Int {
            let store = ZuttoStore.preview([
                PreviewMachine("Studio", items: [.workspace("Shop", tabs: [PreviewTab("zsh")])]),
                PreviewMachine("Attic", standing: standing, items: items),
            ])

            let screen = try HostedScreen(EditingList(isReached: { _ in true }, edit: { _ in }, add: {}).environment(store))

            defer { screen.close() }

            #expect(await eventually { !self.rows(of: screen).isEmpty })
            try await Task.sleep(for: .milliseconds(300))

            return self.rows(of: screen).count
        }

        #expect(try await rows(for: .connecting(.reaching), items: nil) == 1)
        #expect(try await rows(for: .connected, items: []) == 2)
    }

    /// The cells in sight, by their places.
    private func rows(of screen: HostedScreen) -> [IndexPath: ObjectIdentifier] {
        guard let list = screen.view(UICollectionView.self) else {
            return [:]
        }

        return Dictionary(uniqueKeysWithValues: list.indexPathsForVisibleItems.compactMap { place in
            list.cellForItem(at: place).map { (place, ObjectIdentifier($0)) }
        })
    }
}
