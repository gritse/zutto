//
//  ClaudeExecutable.swift
//  Hangar
//

import Foundation

/// Finds the `claude` program when no running Claude Code is at hand to ask.
///
/// An app does not share a shell's search path, so the folders of the app's own `PATH`
/// are tried first, and then the places Claude Code is usually installed in.
nonisolated enum ClaudeExecutable {
    /// Where Claude Code's own installer and the usual package managers put it, under
    /// the home folder or at a fixed place.
    static let usualFolders = ["~/.local/bin", "~/.claude/local", "/opt/homebrew/bin", "/usr/local/bin"]

    /// The search path `claude` is run with: its own folder and the usual folders in
    /// front of the app's. A Claude Code that was installed with a package manager is a
    /// script, and finds the program that runs it, `node`, on the search path. An app
    /// started from the Finder has only the system's folders there.
    static func searchPath(for executable: String, appPath: String?) -> String {
        let own = (executable as NSString).deletingLastPathComponent
        let usual = usualFolders.map { ($0 as NSString).expandingTildeInPath }
        let app = (appPath ?? "").split(separator: ":").map(String.init)

        var folders: [String] = []

        for folder in [own] + usual + app where !folders.contains(folder) {
            folders.append(folder)
        }

        return folders.joined(separator: ":")
    }

    /// The full path of `claude`, or `nil` when it is in none of the folders.
    ///
    /// - Parameters:
    ///   - environment: The app's environment, for its `PATH`.
    ///   - isExecutable: Says whether a path is a program that can be run.
    static func path(
        environment: [String: String],
        isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)
    ) -> String? {
        let searchPath = environment["PATH", default: ""].split(separator: ":").map(String.init)

        for folder in searchPath + usualFolders {
            let candidate = ((folder as NSString).expandingTildeInPath as NSString).appendingPathComponent("claude")

            if isExecutable(candidate) {
                return candidate
            }
        }

        return nil
    }
}
