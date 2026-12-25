//
//  ConnectionSection.swift
//  ZuttoEngineDemo
//

import SwiftUI

/// A machine's one connection as the engine keeps it, which no screen of an app
/// reads, and a button that runs a harmless command on it, as what follows a
/// machine's agent will run that agent: so that side of the engine can be tried by
/// hand before anything uses it.
struct ConnectionSection: View {
    /// The connection's number, where the engine is with it, and whether the app counts as there.
    let number: Int?
    let phase: String
    let isAppThere: Bool

    /// What came of the command that was run last, if one was, and how many were run.
    let outcome: String?
    let runs: Int

    let isRunning: Bool
    let run: () -> Void

    var body: some View {
        Section("Connection") {
            // Each row is one element to whoever reads the screen, a test among them, which says the title and the value.
            LabeledContent("Number", value: number.map { $0.formatted(.number.grouping(.never)) } ?? "none")
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("connection number")

            LabeledContent("Link", value: phase)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("connection phase")

            LabeledContent("The app is", value: isAppThere ? "there" : "away")
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("presence")

            Button("Run a Harmless Command", action: run)
                .disabled(isRunning)

            if isRunning {
                Text("Running…")
                    .accessibilityIdentifier("command outcome")
            } else if let outcome {
                Text("Run \(runs): \(outcome)")
                    .accessibilityIdentifier("command outcome")
            }
        }
    }
}
