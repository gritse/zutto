//
//  SessionProgram+App.swift
//  Hangar
//

import Foundation
import HangarRelay

// The app's own program as the program of a session on this Mac.

extension SessionProgram {
    /// What the app's program calls itself in what it prints as a session's program.
    nonisolated static let appName = "Hangar session"

    /// The app's own program, asked with `session` before the command, whose
    /// sessions answer for themselves to the system's privacy: to macOS each is
    /// Hangar, whoever started it and whatever became of them.
    ///
    /// `nil` when the program does not know where it is.
    ///
    /// The path is the one in the app's bundle, as a path: a session is started
    /// from the file that is there at that moment, which after an update of the app
    /// is the new one, also when whoever starts it still runs the old.
    nonisolated static var thisApp: SessionProgram? {
        guard let path = Bundle.main.executablePath else {
            return nil
        }

        return SessionProgram(executable: path, words: [ProgramMode.sessionWord], name: appName, answersForItself: true)
    }
}
