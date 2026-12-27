//
//  WorkspaceColor+Color.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

extension WorkspaceColor {
    /// The system colour of that name.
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
        default: .accentColor
        }
    }
}
