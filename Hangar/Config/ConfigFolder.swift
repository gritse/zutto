//
//  ConfigFolder.swift
//  Hangar
//

import Foundation

/// The folder Hangar keeps its settings and its list of remote machines in, and what is
/// where inside it.
nonisolated struct ConfigFolder: Equatable, Sendable {
    let url: URL

    /// The settings file, in Ghostty's `key = value` format.
    var config: URL { url.appending(path: "config") }

    /// The folder of the person's own themes, one file for each.
    var themes: URL { url.appending(path: "themes") }

    /// The file that lists the remote machines, in JSON.
    var remotes: URL { url.appending(path: "remotes.json") }
}
