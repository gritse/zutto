//
//  GhosttyConfigFiles.swift
//  Hangar
//

import Foundation

/// Where Ghostty keeps its settings on a Mac.
nonisolated struct GhosttyConfigFiles: Equatable, Sendable {
    /// How many files are read at most, however many `config-file` lines name more.
    static let maxFiles = 64

    /// The config files, in the order Ghostty reads them. A later file overrides an
    /// earlier one, and any of them may be missing.
    var configs: [URL]

    /// The folder of the person's own themes.
    var themes: URL

    /// Ghostty's places under a home folder: `~/.config/ghostty` first, then its folder
    /// in Application Support, and in each `config` before `config.ghostty`, as Ghostty
    /// reads them (`src/config/Config.zig` 4252-4305 at `4344d66`).
    init(home: URL) {
        let xdg = home.appending(path: ".config/ghostty")
        let applicationSupport = home.appending(path: "Library/Application Support/com.mitchellh.ghostty")

        configs = [
            xdg.appending(path: "config"),
            xdg.appending(path: "config.ghostty"),
            applicationSupport.appending(path: "config"),
            applicationSupport.appending(path: "config.ghostty"),
        ]

        themes = xdg.appending(path: "themes")
    }
}
