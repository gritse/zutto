//
//  ZuttoEngineDemoApp.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// The engine's very plain test app: system lists and buttons over the engine's public
/// interface, with no design. It has an identifier of its own, so it stands beside
/// Zutto on a phone with a key and machines of its own.
///
/// Started with `-scene` or `-terminal` it shows one of the engine's made-up scenes
/// or terminals and never makes the real store, so nothing is read or connected
/// (`Start`).
@main
struct ZuttoEngineDemoApp: App {
    var body: some Scene {
        WindowGroup {
            if let terminal = Start.terminal {
                NavigationStack {
                    MadeUpTerminalPage(name: terminal, hasKeyboard: Start.hasKeyboard, message: Start.message)
                }
            } else if let scene = Start.scene {
                SceneCover(scene: scene, canClose: false)
            } else {
                MachineList()
                    .environment(ZuttoStore.live)
            }
        }
    }
}
