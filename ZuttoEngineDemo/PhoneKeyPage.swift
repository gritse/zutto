//
//  PhoneKeyPage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import UIKit
import ZuttoEngine

/// This phone's key: its line for `authorized_keys`, to copy, and the way to another key.
struct PhoneKeyPage: View {
    @Environment(ZuttoStore.self) private var store
    @State private var isAsking = false

    var body: some View {
        List {
            Section("Line for authorized_keys") {
                // `PhoneKey` is a closed enum: every case is listed, so that a new one does not compile here.
                switch store.phoneKey {
                case .making:
                    Label("The key is being made, or the phone does not hand it out now.", systemImage: "hourglass")

                case .ready(let line):
                    ExactText(text: line)
                        .accessibilityIdentifier("key line")

                    Button("Copy") {
                        UIPasteboard.general.string = line
                    }

                    ShareLink(item: line)

                case .unusable:
                    Label("This phone has no key it can use.", systemImage: "exclamationmark.triangle")
                }
            }

            Section {
                Button("Make a New Key…", role: .destructive) {
                    isAsking = true
                }
                .confirmationDialog("Make another key? Every machine then needs the new line.", isPresented: $isAsking, titleVisibility: .visible) {
                    Button("Make a New Key", role: .destructive) {
                        store.makeNewPhoneKey()
                    }
                }
            }
        }
        .navigationTitle("This Phone's Key")
    }
}
