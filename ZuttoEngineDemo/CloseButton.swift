//
//  CloseButton.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A button that closes a tab or a workspace: it asks the engine what closing would
/// end, at the tap, shows that as the system's question when anything runs there,
/// and closes what the question listed.
struct CloseButton: View {
    @Environment(ZuttoStore.self) private var store

    let title: String

    /// What closing would end, asked at the tap; `nil` when it is gone already.
    let question: () -> ClosingQuestion?

    @State private var asked: ClosingQuestion?

    var body: some View {
        Button(title, role: .destructive) {
            guard let question = question() else {
                return
            }

            if question.needsAsking {
                asked = question
            } else {
                store.close(question)
            }
        }
        .confirmationDialog("Close?", item: $asked, titleVisibility: .visible) { question in
            Button("Close", role: .destructive) {
                store.close(question)
            }
        } message: { question in
            Text(question.words)
        }
    }
}
