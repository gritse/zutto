//
//  StorageButton.swift
//  Zutto
//

import SwiftUI

/// The way on from a list that cannot be read. Beginning an empty one asks first.
struct StorageButton: View {
    let action: StorageNotice.Action
    let goOn: () -> Void

    @State private var isAsking = false

    var body: some View {
        ZStack {
            switch action {
            case .tryAgain:
                Button("Try Again") { goOn() }

            case .startOver:
                Button("Start Over…") { isAsking = true }
                    .confirmationDialog("Start with an empty list?", isPresented: $isAsking, titleVisibility: .visible) {
                        Button("Start Over", role: .destructive) { goOn() }
                    } message: {
                        Text("You add your machines again. This iPhone keeps its key, and nothing on the machines is touched.")
                    }
            }
        }
        .font(.headline)
        .buttonStyle(.glassProminent)
        .buttonSizing(.flexible)
        .controlSize(.extraLarge)
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }
}

#Preview {
    StorageButton(action: .startOver) {}
}
