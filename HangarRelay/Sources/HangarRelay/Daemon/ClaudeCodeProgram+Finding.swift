//
//  ClaudeCodeProgram+Finding.swift
//  Hangar
//

import Foundation

// Where `claude` is looked for when no running Claude Code is at hand to ask: an app
// and an agent that launchd started do not share a shell's search path, so the
// folders of the caller's own `PATH` come first, then where Claude Code's installer
// and the usual package and version managers put it. Only folders of the account's
// own and fixed places of the system are named; nothing a client says is a path here.

nonisolated extension ClaudeCodeProgram {
    /// Where version and package managers put the programs they install, beside
    /// `usualFolders`: Volta, asdf, mise, bun, an npm prefix of its own, fnm's
    /// default, MacPorts and Nix. nvm's newest Node comes on top of these.
    public static let managerFolders = [
        "~/.volta/bin",
        "~/.asdf/shims",
        "~/.local/share/mise/shims",
        "~/.bun/bin",
        "~/.npm-global/bin",
        "~/Library/Application Support/fnm/aliases/default/bin",
        "~/.local/share/fnm/aliases/default/bin",
        "/opt/local/bin",
        "~/.nix-profile/bin",
        "/etc/profiles/per-user/\(NSUserName())/bin",
        "/run/current-system/sw/bin",
        "/nix/var/nix/profiles/default/bin",
    ]

    /// Every folder `claude` is looked for in, in order, `~` written out.
    ///
    /// - Parameter environment: The caller's environment, for its `PATH`.
    public static func searchFolders(environment: [String: String]) -> [String] {
        let own = environment["PATH", default: ""].split(separator: ":").map(String.init)
        let installed = (usualFolders + managerFolders).map { ($0 as NSString).expandingTildeInPath }
        var folders: [String] = []

        for folder in own + installed + [newestNVMFolder()].compactMap({ $0 }) where !folders.contains(folder) {
            folders.append(folder)
        }

        return folders
    }

    /// Every `claude` found in the folders, in their order.
    ///
    /// - Parameters:
    ///   - environment: The caller's environment, for its `PATH`.
    ///   - isExecutable: Says whether a path is a program that can be run.
    public static func executables(
        environment: [String: String],
        isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)
    ) -> [String] {
        searchFolders(environment: environment)
            .map { ($0 as NSString).appendingPathComponent("claude") }
            .filter(isExecutable)
    }

    /// The first `claude` found in the folders, or `nil` when there is none.
    public static func executable(
        environment: [String: String],
        isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)
    ) -> String? {
        executables(environment: environment, isExecutable: isExecutable).first
    }

    /// The `bin` folder of the newest Node that nvm installed, or `nil`.
    static func newestNVMFolder(home: String = NSHomeDirectory()) -> String? {
        let versions = home + "/.nvm/versions/node"

        guard let names = try? FileManager.default.contentsOfDirectory(atPath: versions) else {
            return nil
        }

        let newest = names.filter { $0.hasPrefix("v") }.max { versionNumbers($0).lexicographicallyPrecedes(versionNumbers($1)) }

        return newest.map { versions + "/" + $0 + "/bin" }
    }

    /// The numbers of a version such as `v22.11.0`.
    private static func versionNumbers(_ name: String) -> [Int] {
        name.dropFirst().split(separator: ".").map { Int($0) ?? 0 }
    }
}
