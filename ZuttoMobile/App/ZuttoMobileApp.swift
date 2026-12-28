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
            RootScreen()
                .environment(ZuttoStore.ofThisApp)
                .environment(TerminalPictures.ofThisApp)
                .environment(MessageDrafts.ofThisApp)
        }
    }
}

extension TerminalPictures {
    /// The app's pictures of its terminals, kept between two runs; those of made-up
    /// machines are not.
    static let ofThisApp = TerminalPictures(folder: ZuttoStore.ofThisApp.isMadeUp ? nil : folder)
}

extension MessageDrafts {
    /// The app's fields for a message: they are there whichever screen is.
    static let ofThisApp = MessageDrafts(ZuttoStore.ofThisApp.messages)
}

extension ZuttoStore {
    /// The app's one store, made once: the real one, which keeps the person's machines
    /// and connects to them.
    ///
    /// A Debug build that is started with the argument `-preview` takes the made-up
    /// one in its place, which reads no keychain and connects to nothing, and with the
    /// name of a scene after the argument (`-preview firstLaunch`), as UI tests give
    /// one, that scene. The tests the app hosts start it so, as the scheme's test action passes the argument: a test
    /// run never meets a person's machines. So is the store in Xcode's canvas, which
    /// starts the app itself to draw a preview in it, with a word in the environment and
    /// no argument. Xcode 27.2 draws none of the app's windows then, so nobody asks for
    /// this store; the word is heeded because nothing promises that, and the real one
    /// would read the person's key. A Release build has no made-up data, and is always
    /// the real thing.
    static let ofThisApp: ZuttoStore = {
        #if DEBUG
        let process = ProcessInfo.processInfo

        if let argument = process.arguments.firstIndex(of: "-preview") {
            let scene = process.arguments.dropFirst(argument + 1).first.flatMap(PreviewScene.init(rawValue:))

            return .preview(scene ?? .everyday)
        }

        if process.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return .preview()
        }
        #endif

        return .live
    }()
}
