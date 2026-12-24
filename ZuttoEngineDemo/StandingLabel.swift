//
//  StandingLabel.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// Where the app stands with a machine, in a few words.
struct StandingLabel: View {
    let standing: Standing

    var body: some View {
        // `Standing` is a closed enum: every case is listed, so that a new one does not compile here.
        switch standing {
        case .connecting(let stage):
            Label("Connecting: \(stage.words)", systemImage: "arrow.triangle.2.circlepath")

        case .connected:
            Label("Connected", systemImage: "checkmark.circle")

        case .updating:
            Label("Updating", systemImage: "arrow.down.circle")

        case .troubled(let trouble):
            Label("Not connected: \(trouble.kind.rawValue)", systemImage: "exclamationmark.triangle")
        }
    }
}
