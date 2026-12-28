//
//  PicturesWhileAway.swift
//  Zutto
//

import SwiftUI
import ZuttoTerminal

/// Lets go of the terminals' pictures while the app is away, as they are on disk: the less it has in memory, the
/// longer iOS leaves it running. They are there again when it is back.
struct PicturesWhileAway: ViewModifier {
    @Environment(\.scenePhase) private var phase

    let pictures: TerminalPictures

    func body(content: Content) -> some View {
        content
            .task(id: phase) {
                guard phase == .background else {
                    await pictures.loadAgain()

                    return
                }

                // Not before the system has its own picture of the screen, for the app switcher.
                if (try? await Task.sleep(for: .seconds(2))) != nil {
                    pictures.letGoOfMemory()
                }
            }
    }
}
