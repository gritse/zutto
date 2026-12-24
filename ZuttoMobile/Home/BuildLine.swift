//
//  BuildLine.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

/// What the end of Home says of the app itself, so that a person can tell which Zutto
/// is on the phone and compare it with the Zutto on a machine: the release with the
/// app's build number, the commit, the versions of the catalog's protocol it speaks,
/// and, for a debug build, that it reaches other agents than the person's.
nonisolated struct BuildLine: Equatable, Sendable {
    /// The release and the app's build number.
    let app: LocalizedStringResource

    /// The commit the app was built from, or that it is not known.
    let commit: LocalizedStringResource

    /// The versions of the catalog's protocol the app speaks.
    let catalog: LocalizedStringResource

    /// Which agents the app reaches, when they are not the person's own.
    let reach: LocalizedStringResource?

    init(_ build: AppBuild) {
        app = "Zutto \(build.version) (\(build.number))"
        commit = Self.commit(build.commit)
        catalog = Self.catalog(build.catalog)
        reach = Self.reach(of: build.kind)
    }

    private static func commit(_ commit: AppCommit?) -> LocalizedStringResource {
        guard let commit else {
            return "Built from a commit that is not known"
        }

        if commit.hasChanges {
            return "Built from \(commit.name), with changes"
        }

        return "Built from \(commit.name)"
    }

    private static func catalog(_ catalog: CatalogVersion) -> LocalizedStringResource {
        if catalog.minVersion == catalog.version {
            return "Catalog version \(catalog.version)"
        }

        return "Catalog versions \(catalog.minVersion) to \(catalog.version)"
    }

    /// A debug build says so, as its list stays empty on a machine that has only the
    /// person's own Zutto.
    private static func reach(of kind: SessionBuild) -> LocalizedStringResource? {
        switch kind {
        case .release: nil
        case .debug, .tests: "Debug build: it reaches the agents of Debug Zuttos only"
        }
    }
}
