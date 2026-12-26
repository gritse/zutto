//
//  ScenesPage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The engine's made-up data, to look at: every scene, each as a store of its own
/// over the whole screen, and every made-up terminal.
struct ScenesPage: View {
    @State private var scene: PreviewScene?

    var body: some View {
        List {
            Section("Scenes") {
                ForEach(PreviewScene.allCases, id: \.self) { scene in
                    Button(scene.rawValue) {
                        self.scene = scene
                    }
                }
            }

            Section("Terminals") {
                ForEach(MadeUpTerminal.allCases) { terminal in
                    NavigationLink(terminal.rawValue) {
                        MadeUpTerminalPage(name: terminal)
                    }
                }
            }
        }
        .navigationTitle("Made-Up Scenes")
        .fullScreenCover(item: $scene) { scene in
            SceneCover(scene: scene)
        }
    }
}

extension PreviewScene: @retroactive Identifiable {
    public var id: Self {
        self
    }
}
