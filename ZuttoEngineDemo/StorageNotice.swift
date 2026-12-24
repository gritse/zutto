//
//  StorageNotice.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// Says when the list is not kept on the phone, and offers to start over when it
/// cannot be read. Nothing while all is well.
struct StorageNotice: View {
    let storage: Storage
    let startOver: () -> Void

    @State private var isAsking = false

    var body: some View {
        // `Storage` is a closed enum: every case is listed, so that a new one does not compile here.
        switch storage {
        case .ready:
            EmptyView()

        case .notSaved:
            Section("Storage") {
                Text("The list could not be written down. It is as shown until the app ends, and is written at the next change.")
            }

        case .notReadableNow:
            Section("Storage") {
                Text("The phone does not hand the list out now. It is read again when the app is opened.")
            }

        case .unreadable(let isFromANewerApp):
            Section("Storage") {
                Text(isFromANewerApp
                    ? "The list on this phone was written by a newer version of the app, and is not shown."
                    : "The list on this phone cannot be read, and is not shown.")

                Button("Start Over…", role: .destructive) {
                    isAsking = true
                }
                .confirmationDialog("Set the list aside and begin an empty one?", isPresented: $isAsking, titleVisibility: .visible) {
                    Button("Start Over", role: .destructive, action: startOver)
                }
            }
        }
    }
}
