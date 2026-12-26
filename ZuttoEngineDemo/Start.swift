//
//  Start.swift
//  ZuttoEngineDemo
//

import Foundation
import ZuttoEngine

/// What the app was started to show, by its arguments: nothing for the person's
/// machines, or one of the engine's made-up scenes, for a picture of it.
///
///     -scene everyday        the made-up store of a scene, as one page
///     -terminal claudeCode   a made-up terminal, by a name of `MadeUpTerminal`,
///                            with `-keyboard` and `-message <text>` for a picture
enum Start {
    /// The scene named after `-scene`, if any is.
    static let scene: PreviewScene? = value(after: "-scene").flatMap(PreviewScene.init(rawValue:))

    /// The made-up terminal named after `-terminal`, if any is.
    static let terminal: MadeUpTerminal? = value(after: "-terminal").flatMap(MadeUpTerminal.init(rawValue:))

    /// Whether a made-up terminal is to have the keyboard (`-keyboard`), and what
    /// stands in its field for a message (`-message <text>`).
    static let hasKeyboard = ProcessInfo.processInfo.arguments.contains("-keyboard")
    static let message = value(after: "-message") ?? ""

    private static func value(after name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments

        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else {
            return nil
        }

        return arguments[index + 1]
    }
}
