//
//  ClaudeCodeMark.swift
//  Hangar
//

import SwiftUI

/// The mark on a tab, or on a workspace, that has Claude Code running in it.
struct ClaudeCodeMark: View {
    /// The orange Claude Code draws its own name in.
    private static let color = Color(red: 215 / 255, green: 119 / 255, blue: 87 / 255)

    var body: some View {
        Image(systemName: "sparkle")
            .foregroundStyle(Self.color)
            .accessibilityLabel("Running Claude Code")
    }
}

#Preview {
    ClaudeCodeMark()
        .padding()
}
