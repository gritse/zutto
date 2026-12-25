//
//  BuildSection.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// What this app is, and whose Zuttos it reaches on the machines.
struct BuildSection: View {
    let build: AppBuild

    var body: some View {
        Section("This App") {
            LabeledContent("Version", value: "\(build.version) (\(build.number))")
            LabeledContent("Commit", value: build.commit ?? "not said")

            LabeledContent("It reaches", value: build.reachesDebugAgents ? "Debug Zuttos" : "your Zuttos")
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("reaches")
        }
    }
}
