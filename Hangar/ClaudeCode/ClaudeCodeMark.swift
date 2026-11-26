//
//  ClaudeCodeMark.swift
//  Hangar
//

import SwiftUI

/// The mark on a tab, or on a workspace, that has Claude Code running in it. It pulses
/// while Claude Code is at work.
struct ClaudeCodeMark: View {
    var isWorking = false

    /// The orange Claude Code draws its own name in.
    private static let color = Color(red: 215 / 255, green: 119 / 255, blue: 87 / 255)

    var body: some View {
        Image(systemName: "sparkle")
            .foregroundStyle(Self.color)
            .symbolEffect(.pulse, options: .repeating, isActive: isWorking)
            .accessibilityLabel(isWorking ? Text("Claude Code is working") : Text("Running Claude Code"))
    }
}

#Preview {
    HStack {
        ClaudeCodeMark()
        ClaudeCodeMark(isWorking: true)
    }
    .padding()
}
