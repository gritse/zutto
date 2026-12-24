//
//  AppBuild.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

/// What a build of the app is: the release it was built from, its own build number, the
/// commit, which agents it reaches and which versions of the catalog's protocol it
/// speaks to them.
///
/// The app on a phone and the agents on the person's machines are never built together:
/// a Mac updates itself, a Linux machine is updated by hand, and the phone is filled from
/// Xcode. So the app says what it is (`BuildLine`), and whoever compares it with a
/// machine's Zutto reads it there.
nonisolated struct AppBuild: Equatable, Sendable {
    /// The file in the app's bundle that the build writes the commit into (`commit.sh`).
    static let commitFile = (name: "ZuttoCommit", extension: "txt")

    /// The release the app was built from, the project's version.
    let version: String

    /// The iOS app's own build number, which no other part of Zutto has.
    let number: String

    /// The commit the app was built from, or `nil` when the build could not tell.
    let commit: AppCommit?

    /// Which build of Zutto the app is, by its bundle identifier, as the Mac app's: a
    /// debug build reaches the agents of Debug Zuttos alone, so that trying a build
    /// never touches the person's sessions.
    let kind: SessionBuild

    /// The versions of the catalog's protocol the app speaks, as of this build.
    let catalog: CatalogVersion

    init(
        version: String,
        number: String,
        commit: AppCommit?,
        kind: SessionBuild,
        catalog: CatalogVersion = .current
    ) {
        self.version = version
        self.number = number
        self.commit = commit
        self.kind = kind
        self.catalog = catalog
    }

    /// The build an app with this Info.plist, this bundle identifier and this text in
    /// its commit file is. A version or a number the Info.plist does not have is empty.
    init(info: [String: Any], identifier: String?, commit: String?) {
        self.init(
            version: info["CFBundleShortVersionString"] as? String ?? "",
            number: info["CFBundleVersion"] as? String ?? "",
            commit: commit.flatMap(AppCommit.init(written:)),
            kind: SessionBuild(bundleIdentifier: identifier)
        )
    }

    /// The build a bundle is, with the commit its commit file names.
    init(bundle: Bundle) {
        let file = bundle.url(forResource: Self.commitFile.name, withExtension: Self.commitFile.extension)
        let commit = file.flatMap { try? String(contentsOf: $0, encoding: .utf8) }

        self.init(info: bundle.infoDictionary ?? [:], identifier: bundle.bundleIdentifier, commit: commit)
    }

    /// The build this app is, read once.
    static let ofThisApp = AppBuild(bundle: .main)
}
