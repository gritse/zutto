//
//  TerminalTitleTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// The title of an open tab, in the system's bar.
@MainActor
@Suite(.timeLimit(.minutes(1)), .serialized)
struct TerminalTitleTests {
    /// On iOS 27.2 it was ten points wide, with no name to read and nothing to swipe on.
    @Test(arguments: ["zsh", "A name that is much too long for the bar of any iPhone there is"])
    func titleHasTheRoomThatTheButtonsLeave(name: String) async throws {
        let store = ZuttoStore.preview()
        let tab = try store.workspace(called: "Storefront").tabs[0]

        store.rename(tab.id, to: name)

        let screen = try HostedScreen(
            NavigationStack {
                Text("The list").navigationDestination(isPresented: .constant(true)) {
                    TerminalScreen(id: tab.id, pictures: TerminalPictures(), drafts: MessageDrafts(store.messages))
                }
            }
            .environment(store)
        )

        defer { screen.close() }

        func title() -> CGRect? {
            screen.view(UINavigationBar.self).flatMap { bar in bar.topItem?.titleView.map { $0.convert($0.bounds, to: bar) } }
        }

        #expect(await eventually { screen.view(UINavigationBar.self)?.topItem?.titleView != nil })

        let bar = try #require(screen.view(UINavigationBar.self))

        #expect(await eventually(within: .seconds(5)) { (title()?.width ?? 0) > bar.bounds.width * 0.4 })

        // Between the button at its left and the two at its right, and over neither.
        let place = try #require(title())

        #expect(place.minX >= 44)
        #expect(place.maxX <= bar.bounds.width - 88)
    }
}
