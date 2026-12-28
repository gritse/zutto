//
//  AboutSheet.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What this app is, what it is made with, and where to read more.
struct AboutSheet: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                AboutBuildSection(build: store.build)
                AboutLinksSection(links: AboutLink.all)
            }
            .navigationTitle("About Zutto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .holdsFailures()
    }
}

#Preview {
    AboutSheet()
        .environment(ZuttoStore.preview())
}
