//
//  CatalogPlace.swift
//  Zutto
//

import Foundation

/// Where Zutto Agent keeps the catalog of a build of Zutto, beside the build's
/// copies of the agent: the file, and the lock that whoever writes it holds.
///
/// ```
/// ~/Library/Application Support/Zutto/Catalog/catalog.json
/// ~/Library/Application Support/Zutto/Catalog/lock
/// ~/Library/Application Support/Zutto/Catalog/settings.json
/// ```
///
/// A debug build has its own in `Zutto.debug/`, as it has its own sessions.
public nonisolated struct CatalogPlace: Equatable, Sendable {
    /// The folder the file and the lock are in.
    public let folder: String

    public init(folder: String) {
        self.folder = folder
    }

    /// The place of a build's catalog, in Application Support.
    public init(of build: SessionBuild, in support: URL = .applicationSupportDirectory) {
        self.init(folder: support.appending(path: build.supportFolder).appending(path: "Catalog").path)
    }

    /// The catalog.
    public var file: String {
        folder + "/catalog.json"
    }

    /// The settings of the Zutto on the Mac, as the agent keeps them
    /// (`CatalogSettings`): beside the catalog, and not in it, so that an agent that
    /// does not know them leaves them as they are.
    public var settings: String {
        folder + "/settings.json"
    }

    /// The colors in effect, as the Zutto on the Mac told them last
    /// (`CatalogSettings.colors`): one object, as a `restyle` carries them, beside
    /// the catalog, so that a holder started before any Zutto connects has them.
    public var colors: String {
        folder + "/colors.json"
    }

    /// What the agent that keeps the catalog holds an exclusive `flock` on, for as
    /// long as it runs.
    public var lock: String {
        folder + "/lock"
    }
}
