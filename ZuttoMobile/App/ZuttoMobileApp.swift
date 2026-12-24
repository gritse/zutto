//
//  ZuttoMobileApp.swift
//  Zutto
//

import SwiftUI

/// Zutto on an iPhone: a window onto the agents that keep sessions running on the
/// person's Macs and Linux machines. Nothing runs on the phone itself.
@main
struct ZuttoMobileApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView(build: BuildLine(.ofThisApp))
        }
    }
}
