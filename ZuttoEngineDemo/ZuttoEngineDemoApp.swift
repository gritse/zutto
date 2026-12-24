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
@main
struct ZuttoEngineDemoApp: App {
    var body: some Scene {
        WindowGroup {
            MachineList()
                .environment(ZuttoStore.live)
        }
    }
}
