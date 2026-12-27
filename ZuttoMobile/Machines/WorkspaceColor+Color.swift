//
//  WorkspaceColor+Color.swift
//  Zutto
//

import SwiftUI
import UIKit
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

    var name: LocalizedStringResource {
        switch self {
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .gray: "Gray"
        default: "Other"
        }
    }

    /// A dot in the colour for a menu, which draws a symbol in the colour of its text
    /// unless the image brings its own.
    var dot: Image {
        let symbol = UIImage(systemName: "circle.fill")?.withTintColor(UIColor(color), renderingMode: .alwaysOriginal)

        return Image(uiImage: symbol ?? UIImage())
    }
}
