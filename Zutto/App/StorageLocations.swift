//
//  StorageLocations.swift
//  Zutto
//

import Foundation

/// Where the app keeps its files: the settings and the remote machines it reads, and
/// the layout and the recent directories it saves.
///
/// They are the person's own places, unless the `ZUTTO_HOME` environment variable
/// names a folder. Then everything is read and written under that folder, so a launch
/// for testing neither shows nor changes the person's config and layout, and knows
/// none of their machines.
nonisolated struct StorageLocations: Equatable, Sendable {
    /// The environment variable that names one folder to keep everything in.
    static let homeVariable = "ZUTTO_HOME"

    /// The person's own places.
    static let standard = StorageLocations(
        configDirectory: FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/zutto"),
        layoutFile: URL.applicationSupportDirectory.appending(path: "Zutto/layout.json")
    )

    /// The folder holding `config`, `themes` and `remotes.json`.
    let configDirectory: URL

    /// The file the layout is kept in between launches.
    let layoutFile: URL
}

nonisolated extension StorageLocations {
    /// Everything in one folder: `config`, `themes` and `remotes.json` at its top,
    /// `layout.json` and `recent-directories.json` beside them.
    init(home: URL) {
        self.init(configDirectory: home, layoutFile: home.appending(path: "layout.json"))
    }

    /// The places for a launch with this environment: the folder `ZUTTO_HOME` names,
    /// or else the person's own places. The folder may start with `~`.
    init(environment: [String: String]) {
        guard let home = environment[Self.homeVariable], !home.isEmpty else {
            self = .standard

            return
        }

        let path = (home as NSString).expandingTildeInPath

        self = StorageLocations(home: URL(filePath: path, directoryHint: .isDirectory))
    }
}

nonisolated extension StorageLocations {
    /// The file the recent directories are kept in between launches, beside the layout.
    var recentDirectoriesFile: URL {
        layoutFile.deletingLastPathComponent().appending(path: "recent-directories.json")
    }

    /// The folder the scripts of the shell integration are written under for the old
    /// view's shells, beside the layout: a session's shell has them from its agent.
    var shellScriptsFolder: URL {
        layoutFile.deletingLastPathComponent().appending(path: "shell-integration")
    }

    /// The one folder `ZUTTO_HOME` named, or `nil` for the person's own places.
    var home: String? {
        self == .standard ? nil : configDirectory.path
    }
}
