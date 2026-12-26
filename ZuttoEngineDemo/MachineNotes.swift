//
//  MachineNotes.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// What a machine's row does not say, each as a line when there is something to say:
/// what is wrong in the engine's own sentence, the host key it asks about or shows
/// in place of the trusted one, and that its sessions end at logout.
struct MachineNotes: View {
    let machine: Machine

    var body: some View {
        if case .troubled(let trouble) = machine.standing {
            VStack(alignment: .leading) {
                Text(trouble.explanation)

                Text(trouble.isTriedAgain ? "Tried again by itself" : "Tried again when you ask")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)
        }

        if let question = machine.hostKeyQuestion {
            LabeledContent("Asks about its key", value: question.shown.fingerprint)
                .font(.footnote)
        }

        if let changed = machine.changedHostKey {
            LabeledContent("Shows another key", value: changed.fingerprint)
                .font(.footnote)
        }

        if machine.endsAtLogout {
            Text("Its sessions end at logout")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
