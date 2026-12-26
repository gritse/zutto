//
//  HostKeyScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The one question a machine asks before anything else happens: whether the key it
/// shows is its own. Nothing was said to the machine yet, and the login is tried only
/// once the key is trusted.
struct HostKeyScreen: View {
    let question: HostKeyQuestion
    let trust: () -> Void
    let cancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                HostKeyHeader()
                HostKeyBox(title: "\(question.shown.kind) fingerprint", text: question.shown.fingerprint)
                HostKeyCommand(command: question.command)
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .safeAreaBar(edge: .bottom) {
            HostKeyButtons(trust: trust, cancel: cancel)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview(.hostKeyUnknown)

    if let question = store.machines[0].hostKeyQuestion {
        HostKeyScreen(question: question, trust: {}, cancel: {})
    }
}
