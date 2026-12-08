//
//  SessionFolder.swift
//  Hangar
//

import Foundation

/// Where the socket of a session is that is asked for by a name, and what a name is.
///
/// ```
/// hangar-session start 8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91
///                      └─ /tmp/hangar-1000/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91
/// ```
///
/// Whoever asks from another machine cannot know a path there. So the program is
/// given a name, and finds the folder itself: one fixed place for each user, the same
/// whatever the login looks like, so that the `start` of one login and the `connect`
/// of another agree (`Platform.sessionFolder`).
///
/// A variable in the environment names another folder. That is for trying things out
/// and for tests, so that nothing of theirs lands among the person's sessions.
public nonisolated enum SessionFolder {
    /// The variable that names another folder than the usual one. Its value has to
    /// be an absolute path.
    static let variable = "HANGAR_SESSION_FOLDER"

    /// How many bytes a name may have. A UUID has 36.
    static let maxNameLength = 64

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

    /// Whether a word can name a session: 1 to 64 of the letters A to Z and a to z,
    /// the digits, `.`, `_` and `-`, and no dot at the start, where the name a socket
    /// has until it listens begins with one. A UUID is such a name, and none needs
    /// quoting in a command line that goes through `ssh`.
    static func isName(_ word: String) -> Bool {
        let bytes = word.utf8

        guard (1...maxNameLength).contains(bytes.count), bytes.first != UInt8(ascii: ".") else {
            return false
        }

        return bytes.allSatisfy(isAllowed)
    }

    /// The path of the socket of the session of this name in a folder.
    public static func socket(named name: String, in folder: String) -> String {
        folder.hasSuffix("/") ? folder + name : folder + "/" + name
    }

    private static func isAllowed(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"):
            true

        case UInt8(ascii: "."), UInt8(ascii: "_"), UInt8(ascii: "-"):
            true

        default:
            false
        }
    }
}
