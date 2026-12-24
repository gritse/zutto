//
//  StageRows.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The stages of a connection, each marked as done, under way, failed or still to come.
struct StageRows: View {
    let standing: Standing

    var body: some View {
        ForEach(ConnectionStage.allCases, id: \.self) { stage in
            LabeledContent(stage.words, value: mark(of: stage))
        }
    }

    private func mark(of stage: ConnectionStage) -> String {
        switch standing {
        case .connected:
            "done"

        case .updating:
            stage < .agent ? "done" : "under way"

        case .connecting(let now):
            stage < now ? "done" : stage == now ? "under way" : "to come"

        case .troubled(let trouble):
            stage < trouble.stage ? "done" : stage == trouble.stage ? "failed" : "to come"
        }
    }
}
