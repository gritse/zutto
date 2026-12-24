//
//  AppBuild+Samples.swift
//  Zutto
//

import ZuttoProtocol

nonisolated extension AppBuild {
    /// A build for previews and tests: the person's own, of a known commit.
    static func sample(
        version: String = "0.1.8",
        number: String = "1",
        commit: AppCommit? = AppCommit(name: "a99aeb4c"),
        kind: SessionBuild = .release,
        catalog: CatalogVersion = CatalogVersion(version: 4, minVersion: 4)
    ) -> AppBuild {
        AppBuild(version: version, number: number, commit: commit, kind: kind, catalog: catalog)
    }

    /// A debug build, of a checkout with changes.
    static let debugSample = sample(commit: AppCommit(name: "a99aeb4c", hasChanges: true), kind: .debug)
}
