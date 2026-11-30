//
//  WorkspaceColor+Color.swift
//  Hangar
//

import SwiftUI

// How each workspace colour looks and what it is called.

extension WorkspaceColor {
    /// The system colour of that name, which follows the light and the dark appearance.
    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .gray: .gray
        }
    }

    /// The colour in words, for VoiceOver and the pointer's help tag.
    var label: LocalizedStringResource {
        switch self {
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .gray: "Gray"
        }
    }
}
