//
//  ListRowIcon.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a row of the list has in front of its name.
enum ListRowIcon {
    case symbol(String, Color)
    case claude

    static let folder = ListRowIcon.symbol("folder", .secondary)

    /// The icon the person gave the workspace. Without one it is the Claude logo while
    /// Claude Code runs there, and a terminal otherwise, as on the Mac.
    init(of workspace: Workspace) {
        if workspace.icon == nil, workspace.runsClaudeCode {
            self = .claude
        } else {
            self = .symbol(workspace.icon ?? "terminal", workspace.color?.color ?? .accentColor)
        }
    }
}
