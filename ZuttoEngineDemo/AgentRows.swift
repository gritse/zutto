//
//  AgentRows.swift
//  ZuttoEngineDemo
//

import SwiftUI

/// Zutto on a machine that is connected, as it said of itself when it answered: its
/// version, and whether the sessions there end when the person logs out of the
/// machine.
struct AgentRows: View {
    let version: String?
    let endsAtLogout: Bool

    var body: some View {
        LabeledContent("Zutto there", value: version ?? "says no version")
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("agent version")

        if endsAtLogout {
            Text("Sessions there end when you log out of the machine, which leaving this app does.")
        }
    }
}
