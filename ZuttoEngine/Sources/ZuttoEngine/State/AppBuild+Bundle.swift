//
//  AppBuild+Bundle.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol

nonisolated extension AppBuild {
    /// The build kind whose agents the app reaches on the machines, as the shared
    /// library names it.
    var agents: SessionBuild {
        reachesDebugAgents ? .debug : .release
    }

    /// The build an app with this Info.plist, this bundle identifier and this text in
    /// its commit file is. A version or a number the Info.plist does not have is
    /// empty. The identifier says which agents it reaches, as the Mac app's does, but
    /// for the app's own Debug build (`debugAppOnThePersonsAgents`).
    init(info: [String: Any], identifier: String?, commit: String?) {
        let line = commit?.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) }

        self.init(
            version: info["CFBundleShortVersionString"] as? String ?? "",
            number: info["CFBundleVersion"] as? String ?? "",
            commit: line.flatMap { $0.isEmpty ? nil : $0 },
            reachesDebugAgents: SessionBuild(bundleIdentifier: identifier) == .debug && identifier != Self.debugAppOnThePersonsAgents
        )
    }

    /// The Debug build of the app for iOS, which reaches the person's own Zuttos while
    /// its screens are drawn, and not those of Debug Zuttos. To be taken out before the
    /// app is released: a build under test then acts on nobody's work again.
    private static let debugAppOnThePersonsAgents = "com.secfolder.Zutto.debug"

    /// The build a bundle is, with the commit its commit file names, if the build
    /// wrote one (`ZuttoCommit.txt`).
    init(bundle: Bundle) {
        let file = bundle.url(forResource: "ZuttoCommit", withExtension: "txt")

        self.init(
            info: bundle.infoDictionary ?? [:],
            identifier: bundle.bundleIdentifier,
            commit: file.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        )
    }
}
