//
//  Attention+Mark.swift
//  Hangar
//

import SwiftUI

// How each reason for attention looks as a mark.

extension Attention {
    /// The SF Symbol that stands for the reason.
    var symbolName: String {
        switch self {
        case .finished: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .needsInput: "exclamationmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .finished: .green
        case .failed: .red
        case .needsInput: .orange
        }
    }

    /// The reason in words, for VoiceOver.
    var label: LocalizedStringResource {
        switch self {
        case .finished: "Finished"
        case .failed: "Failed"
        case .needsInput: "Needs input"
        }
    }
}
