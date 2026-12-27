//
//  ListRowIcon.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a row of the list, and the title of a terminal, has in front of its name.
enum ListRowIcon: Equatable {
    case symbol(String, Color)
    case claude(Color)

    static let folder = ListRowIcon.symbol("folder", .secondary)

    /// The icon the person gave the workspace. Without one it is the Claude logo while
    /// Claude Code runs there, and a terminal otherwise, as on the Mac. Either has the
    /// colour the person chose.
    init(of workspace: Workspace) {
        if workspace.icon == nil, workspace.runsClaudeCode {
            self = .claude(workspace.color?.color ?? ClaudeLogo.clay)
        } else {
            self = .symbol(workspace.icon ?? "terminal", workspace.color?.color ?? .accentColor)
        }
    }

    /// The icon of one tab: its workspace's, but that the Claude logo is there only while
    /// Claude Code runs in this very tab.
    init(of tab: WorkspaceTab, in workspace: Workspace?) {
        if workspace?.icon == nil, tab.runsClaudeCode {
            self = .claude(workspace?.color?.color ?? ClaudeLogo.clay)
        } else {
            self = .symbol(workspace?.icon ?? "terminal", workspace?.color?.color ?? .accentColor)
        }
    }
}
