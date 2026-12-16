//
//  CatalogPlace+Build.swift
//  Zutto
//

import Foundation

// Where the catalog of a build of Zutto is on a Mac: in Application Support, beside the
// build's copies of the agent.

public nonisolated extension CatalogPlace {
    /// The place of a build's catalog, in Application Support.
    init(of build: SessionBuild, in support: URL = .applicationSupportDirectory) {
        self.init(folder: support.appending(path: build.supportFolder).appending(path: "Catalog").path)
    }
}
