//
//  TabSignal+Dot.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

// How each signal looks as a dot.

extension TabSignal {
    /// The SF Symbol the dot is drawn with: a ring while there is nothing to tell, and a
    /// filled dot otherwise.
    var symbolName: String {
        self == .idle ? "circle" : "circle.fill"
    }

    /// Orange is, among the signals, for a tab that needs the person and for nothing else.
    var color: Color {
        switch self {
        case .idle: .secondary
        case .finished: .green
        case .working: .blue
        case .failed: .red
        case .needsInput: .orange
        }
    }

    /// Whether the dot fades in and out. Only work in progress moves: a dot that asks for
    /// the person stays still, because what blinks all the time gets tuned out. Nothing
    /// moves for a person who has Reduce Motion on.
    func pulses(reducingMotion: Bool) -> Bool {
        self == .working && !reducingMotion
    }

    /// Whether the dot has a ring of its own color around it, which makes it the one that
    /// stands out in a row of dots.
    var hasHalo: Bool {
        self == .needsInput
    }

    /// The signal in words, for VoiceOver.
    var label: LocalizedStringResource {
        switch self {
        case .idle: "Idle"
        case .finished: "Finished"
        case .working: "Working"
        case .failed: "Failed"
        case .needsInput: "Needs input"
        }
    }
}
