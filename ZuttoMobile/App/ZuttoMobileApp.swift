//
//  ZuttoMobileApp.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// Zutto on an iPhone: a window onto the agents that keep sessions running on the
/// person's Macs and Linux machines. Nothing runs on the phone itself.
///
/// Everything below the screens is the engine's: one store, handed down to every
/// screen, which reads its objects and calls its functions.
@main
struct ZuttoMobileApp: App {
    var body: some Scene {
        WindowGroup {
            FirstScreen()
                .environment(ZuttoStore.ofThisApp)
        }
    }
}

extension ZuttoStore {
    /// The app's one store, made once: the real one, which keeps the person's machines
    /// and connects to them.
    ///
    /// A Debug build that is started with the argument `-preview` takes the made-up
    /// one in its place, which reads no keychain and connects to nothing. The tests the
    /// app hosts start it so, as the scheme's test action passes the argument: a test
    /// run never meets a person's machines. A Release build has no made-up data, and
    /// is always the real thing.
    static let ofThisApp: ZuttoStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-preview") {
            return .preview()
        }
        #endif

        return .live
    }()
}
