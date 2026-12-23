//
//  ReleasePage.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// The page of the GitHub release a Linux machine's `zutto-session` comes from: the
/// one of this Zutto's version for a Release build, whose program the machine needs,
/// and the list of releases for a Debug build, which has no release of its own. Zutto
/// installs nothing on a machine: the person takes the program from there.
nonisolated struct ReleasePage: Equatable, Sendable {
    /// Where the releases are.
    static let releases = "https://github.com/gritse/zutto/releases"

    /// The page's address.
    let url: String

    /// - Parameters:
    ///   - version: This Zutto's version, or `nil` when it has none.
    ///   - build: Which build kind this Zutto is.
    init(version: String?, build: SessionBuild) {
        guard build == .release, let version, !version.isEmpty else {
            url = Self.releases

            return
        }

        url = Self.releases + "/tag/v" + version
    }

    /// The page for this Zutto.
    static var ofThisApp: ReleasePage {
        ReleasePage(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, build: .ofThisApp)
    }

    /// A text with a link to this Zutto's page the person can follow: where it names the
    /// page's address, or on these words of it.
    static func linked(_ text: String, on words: String? = nil) -> AttributedString {
        var linked = AttributedString(text)
        let page = ofThisApp.url

        if let range = linked.range(of: words ?? page) {
            linked[range].link = URL(string: page)
        }

        return linked
    }
}
