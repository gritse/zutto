//
//  ToolBundle.swift
//  Zutto
//

import Foundation

/// The app `zutto` came with, found from the tool's own path with the links followed:
/// the tool is `Zutto.app/Contents/Helpers/zutto`, and is started through the link
/// `Application Support/Zutto/bin/zutto`, whose folder is no bundle.
nonisolated struct ToolBundle: Equatable, Sendable {
    /// The app's `Contents` folder.
    let contents: URL

    /// The app of a tool at this path, or `nil` for a tool that is not in an app's
    /// `Contents/Helpers`, as one Xcode built beside the app.
    init?(executable: String) {
        let tool = URL(filePath: executable).resolvingSymlinksInPath()
        let helpers = tool.deletingLastPathComponent()
        let contents = helpers.deletingLastPathComponent()

        guard helpers.lastPathComponent == "Helpers", contents.lastPathComponent == "Contents" else {
            return nil
        }

        self.contents = contents
    }

    /// The themes that come with the app, as the app finds them.
    var bundledThemes: URL? {
        let themes = contents.appending(path: "Resources/GhosttyThemes.bundle")

        return FileManager.default.fileExists(atPath: themes.path) ? themes : nil
    }

    /// The app's version, as its `Info.plist` says it.
    var version: String? {
        let info = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))

        return info?["CFBundleShortVersionString"] as? String
    }
}
