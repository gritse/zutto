//
//  SessionFolder+ThisMachine.swift
//  Zutto
//

import Foundation

// The folder of the named sessions on the machine this process runs on, read from the
// system and the environment.

nonisolated extension SessionFolder {
    /// The variable that names another folder than the usual one. Its value has to
    /// be an absolute path.
    static let variable = "ZUTTO_SESSION_FOLDER"

    /// The folder on this system when nothing says otherwise.
    static var usual: String {
        Platform.sessionFolder
    }

    /// The folder to look in: the one the variable names, or the usual one.
    ///
    /// - Returns: `nil` when the variable names a folder by a path that is not
    ///   absolute: a session changes to the root folder, where such a path would
    ///   name another place.
    static func current(in environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        guard let named = environment[variable], !named.isEmpty else {
            return usual
        }

        guard named.hasPrefix("/") else {
            return nil
        }

        return named
    }
}
