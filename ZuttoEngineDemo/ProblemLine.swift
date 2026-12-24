//
//  ProblemLine.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The engine's sentence for what will not do in a field. An empty field has none.
struct ProblemLine: View {
    let problem: MachineDraft.Problem?

    var body: some View {
        if let explanation = problem?.explanation {
            Text(explanation)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}
