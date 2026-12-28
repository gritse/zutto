//
//  TerminalFacts.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// What the engine says of a terminal, as two lines of text, and at their end what
/// the system says of the app: in front, in front and not active, as under Control
/// Centre, or in the background.
struct TerminalFacts: View {
    @Environment(\.scenePhase) private var phase

    let cover: TerminalCover?
    let hasPicture: Bool
    let takesInput: Bool
    let refusedInputs: Int
    let doubtfulInput: DoubtfulInput?
    let messageInDoubt: String?
    let grid: TerminalGrid?
    let isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "cover: \(cover.words) · picture: \(hasPicture ? "yes" : "no") · grid: \(gridWords)")
                .accessibilityIdentifier("terminal state")

            Text(verbatim: "takes input: \(takesInput ? "yes" : "no") · refused: \(refusedInputs) · doubt: \(doubtWords) · keyboard: \(isFocused ? "yes" : "no") · app: \(phaseWords)")
                .accessibilityIdentifier("terminal input")
        }
        .font(.caption2.monospaced())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    private var phaseWords: String {
        switch phase {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }

    private var gridWords: String {
        grid.map { "\($0.columns)x\($0.rows)" } ?? "none"
    }

    private var doubtWords: String {
        switch (messageInDoubt, doubtfulInput) {
        case (let text?, _): "message of \(text.count)"
        case (nil, .keys): "keys"
        case (nil, nil): "none"
        }
    }
}

#Preview {
    TerminalFacts(
        cover: .opening(isSlow: true),
        hasPicture: false,
        takesInput: false,
        refusedInputs: 3,
        doubtfulInput: .keys,
        messageInDoubt: nil,
        grid: TerminalGrid(columns: 53, rows: 26),
        isFocused: true
    )
}
