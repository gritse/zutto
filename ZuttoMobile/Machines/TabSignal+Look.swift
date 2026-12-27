//
//  TabSignal+Look.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

extension TabSignal {
    /// Its symbol; `nil` for one that is not said, and for work, whose dots move.
    var symbolName: String? {
        switch self {
        case .idle, .working: nil
        case .finished: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .needsYou: "exclamationmark.circle.fill"
        }
    }

    /// The Mac app's colour for it. Orange is for what needs the person alone.
    var color: Color {
        switch self {
        case .idle: .secondary
        case .finished: .green
        case .working: .blue
        case .failed: .red
        case .needsYou: .orange
        }
    }

    /// It in words, for VoiceOver and for a menu.
    var words: LocalizedStringResource {
        switch self {
        case .idle: "Idle"
        case .finished: "Finished"
        case .working: "Working"
        case .failed: "Failed"
        case .needsYou: "Needs you"
        }
    }
}
