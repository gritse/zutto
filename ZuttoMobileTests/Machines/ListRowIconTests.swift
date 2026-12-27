//
//  ListRowIconTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// Which icon a workspace has in the list, and in which colour.
@MainActor
struct ListRowIconTests {
    private func icon(_ icon: String? = nil, _ color: WorkspaceColor? = nil, claude: Bool) throws -> ListRowIcon {
        let store = ZuttoStore.preview([PreviewMachine("Studio", items: [
            .workspace("Shop", icon: icon, color: color, tabs: [PreviewTab("zsh"), PreviewTab("work", runsClaudeCode: claude)]),
        ])])

        return ListRowIcon(of: try store.workspace(called: "Shop"))
    }

    @Test func workspaceIsATerminalUntilItIsGivenAnIcon() throws {
        #expect(try icon(claude: false) == .symbol("terminal", .accentColor))
        #expect(try icon(nil, .green, claude: false) == .symbol("terminal", .green))
        #expect(try icon("cart", .green, claude: false) == .symbol("cart", .green))
    }

    @Test func claudeCodeInAnyTabShowsItsLogoInTheChosenColour() throws {
        #expect(try icon(claude: true) == .claude(ClaudeLogo.clay))
        #expect(try icon(nil, .purple, claude: true) == .claude(.purple))
    }

    @Test func chosenIconStaysWhileClaudeCodeRuns() throws {
        #expect(try icon("cart", claude: true) == .symbol("cart", .accentColor))
        #expect(try icon("terminal", claude: true) == .symbol("terminal", .accentColor))
    }
}
