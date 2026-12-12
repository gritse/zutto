//
//  ToolBundle.swift
//  Zutto
//

import Foundation

/// The app `zutto` came with, found from the tool's own path with the links followed:
/// the tool is `Zutto.app/Contents/Helpers/zutto`, and is started through the link
/// `Application Support/Zutto/bin/zutto`, whose folder is no bundle. What the tool
/// needs of the app is read once, when it is found.
nonisolated struct ToolBundle: Equatable, Sendable {
    /// The app's `Contents` folder.
    let contents: URL

    /// The themes that come with the app, as the app finds them.
    let bundledThemes: URL?

    /// The app's version, as its `Info.plist` says it.
    let version: String?

    /// The app of a tool at this path, or `nil` for a tool that is not in an app's
    /// `Contents/Helpers`, as one Xcode built beside the app.
    init?(executable: String) {
        let tool = URL(filePath: executable).resolvingSymlinksInPath()
        let helpers = tool.deletingLastPathComponent()
        let contents = helpers.deletingLastPathComponent()

        guard helpers.lastPathComponent == "Helpers", contents.lastPathComponent == "Contents" else {
            return nil
        }

        let themes = contents.appending(path: "Resources/GhosttyThemes.bundle")
        let info = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))

        self.contents = contents
        bundledThemes = FileManager.default.fileExists(atPath: themes.path) ? themes : nil
        version = info?["CFBundleShortVersionString"] as? String
    }
}
