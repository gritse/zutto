//
//  AboutBuildSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Which build is on this phone, to be read out or copied when something is asked about it.
struct AboutBuildSection: View {
    let build: AppBuild

    var body: some View {
        Section {
            LabeledContent("Version") {
                Text(verbatim: "\(build.version) (\(build.number))")
            }

            if let commit = build.commit {
                LabeledContent("Commit") {
                    Text(verbatim: commit)
                }
            }
        }
        .textSelection(.enabled)
    }
}

#Preview {
    Form {
        AboutBuildSection(build: AppBuild(version: "1.0", number: "7", commit: "35d64511", reachesDebugAgents: false))
    }
}
