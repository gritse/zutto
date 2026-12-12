//
//  ClaudeSkillAlerts.swift
//  Zutto
//

import SwiftUI

/// Offers to configure Zutto with Claude Code, says that Claude Code was not found,
/// and says why the skill or the config could not be written.
struct ClaudeSkillAlerts: ViewModifier {
    @Binding var isOffered: Bool
    @Binding var isClaudeMissing: Bool
    @Binding var isTabNotOpened: Bool

    /// Where the skill goes, as the offer names it.
    let skillFolder: String

    /// Why writing failed, or `nil` while nothing has.
    @Binding var failure: String?

    let accept: () -> Void
    let openAnyway: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("Configure Zutto with Claude Code?", isPresented: $isOffered) {
                Button("Add Skill and Open Claude Code", action: accept)

                Button("Not Now", role: .cancel) {}
            } message: {
                Text("Zutto can add a small skill to Claude Code (\(skillFolder)) that knows how Zutto's settings work, and open a tab where Claude asks what you would like to change. Your config is read by your own Claude Code. Later: Zutto ▸ Configure with Claude Code…")
            }
            .alert("Claude Code was not found", isPresented: $isClaudeMissing) {
                Button("Open Tab Anyway", action: openAnyway)

                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Zutto looked for claude on its search path and in \(ClaudeExecutable.usualFolders.joined(separator: ", ")). Install Claude Code from claude.com/product/claude-code, or open the tab anyway, with Zutto's skill: your shell may find a claude that Zutto does not.")
            }
            .alert("The tab for Claude Code could not be opened", isPresented: $isTabNotOpened) {
                Button("OK") {}
            } message: {
                Text("This Mac's Zutto Agent, which keeps its tabs, has not answered yet. The skill is there: try again in a moment with Zutto ▸ Configure with Claude Code….")
            }
            .alert("Claude Code could not be set up", isPresented: $failure.isPresent, presenting: failure) { _ in
                Button("OK") {}
            } message: { failure in
                Text(failure)
            }
    }
}

#Preview("Offer") {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(
            ClaudeSkillAlerts(
                isOffered: .constant(true),
                isClaudeMissing: .constant(false),
                isTabNotOpened: .constant(false),
                skillFolder: "~/.claude/skills/zutto",
                failure: .constant(nil),
                accept: {},
                openAnyway: {}
            )
        )
}

#Preview("Claude Code missing") {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(
            ClaudeSkillAlerts(
                isOffered: .constant(false),
                isClaudeMissing: .constant(true),
                isTabNotOpened: .constant(false),
                skillFolder: "~/.claude/skills/zutto",
                failure: .constant(nil),
                accept: {},
                openAnyway: {}
            )
        )
}
