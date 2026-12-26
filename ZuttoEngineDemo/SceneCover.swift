//
//  SceneCover.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// One made-up scene over the whole screen, with a store of its own that every page
/// under it reads: so a scene is walked through as the person's own machines are.
struct SceneCover: View {
    @Environment(\.dismiss) private var dismiss

    let scene: PreviewScene

    /// Whether the cover can be closed: not where the app was started to show the scene.
    var canClose = true

    @State private var store: ZuttoStore?

    var body: some View {
        NavigationStack {
            if let store {
                ScenePage(title: scene.rawValue)
                    .routes()
                    .toolbar {
                        if canClose {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Close") {
                                    dismiss()
                                }
                            }
                        }
                    }
                    .environment(store)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let store {
                FailedChangesBar()
                    .environment(store)
            }
        }
        .onAppear {
            if store == nil {
                store = .preview(scene)
            }
        }
    }
}
