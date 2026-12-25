//
//  ConnectionSection.swift
//  ZuttoEngineDemo
//

import SwiftUI

/// A machine's one connection as the engine keeps it, which no screen of an app
/// reads: so that what is below a machine's standing can be seen by whoever tries the
/// engine by hand, and by the test that drives this app.
struct ConnectionSection: View {
    /// The connection's number, where the engine is with it, and whether the app counts as there.
    let number: Int?
    let phase: String
    let isAppThere: Bool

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
        }
    }
}
