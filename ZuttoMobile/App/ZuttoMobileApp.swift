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
/// screen, which reads its objects and calls its functions. While the person tries the
/// demo it is another store, and the screens begin anew (`ShownStore`).
@main
struct ZuttoMobileApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            // Made here and not with the app, which begins before the system has it.
            let shown = ShownStore.ofThisApp.shown

            RootScreen()
                .id(ObjectIdentifier(shown.store))
                .environment(shown.store)
                .environment(shown.pictures)
                .environment(shown.drafts)
                .environment(ShownStore.ofThisApp)
                .task {
                    AttachmentMaker.removeLeftovers()
                    ZuttoStore.removeLeftoversOfDemos()
                    await AwakeWhileSending.follow(ZuttoStore.ofThisApp.messages)
                }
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

#if DEBUG
/// The name a UI test has the made-up store keep under what was not finished, if it does.
let nameToKeepUnder: String? = {
    let arguments = ProcessInfo.processInfo.arguments

    return arguments.firstIndex(of: "-keeping").flatMap { arguments.dropFirst($0 + 1).first }
}()
#endif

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
    /// no argument. With `-keeping` and a name, the made-up store keeps what was not finished
    /// under that name, and the app ends once it is left, for a UI test that starts it again. Xcode 27.2 draws none of the app's windows then, so nobody asks for
    /// this store; the word is heeded because nothing promises that, and the real one
    /// would read the person's key. A Release build has no preview's data, and is
    /// always the real thing, but for the demo (`ShownStore`).
    static let ofThisApp: ZuttoStore = {
        #if DEBUG
        let process = ProcessInfo.processInfo

        if let name = nameToKeepUnder {
            EndedWhileAway.begin()

            return .preview(keepingUnfinishedIn: .cachesDirectory.appending(path: name, directoryHint: .isDirectory))
        }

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
