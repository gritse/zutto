//
//  ToolLink.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

/// The link through which a shell on this Mac runs `zutto`, the app's tool:
/// `Application Support/Zutto/bin/zutto` (`Zutto.debug/` for a debug build), beside
/// `zutto-session`, pointed at the tool inside the app that launched last, at every
/// launch, as `StableLink` points its link: made under a name of its own and renamed
/// over the one there. Nothing is installed elsewhere: the tabs have the folder on
/// their `PATH` (`ToolFolder`).
nonisolated enum ToolLink {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "App")

    /// The tool inside an app.
    static func tool(inApp app: URL) -> String {
        app.appending(path: "Contents/Helpers/" + ToolFolder.toolName).path
    }

    /// The link's folder for this build.
    static var folder: String {
        StableLink.folder(of: .ofThisApp)
    }

    /// The link's folder when the link leads to a program, else `nil`: what the shells
    /// are told.
    static func linkedFolder(_ folder: String = folder) -> String? {
        FileManager.default.isExecutableFile(atPath: folder + "/" + ToolFolder.toolName) ? folder : nil
    }

    /// Points the link at the tool inside this app, and says in the log when it cannot.
    static func pointAtThisApp() {
        let tool = tool(inApp: Bundle.main.bundleURL)

        guard FileManager.default.isExecutableFile(atPath: tool) else {
            logger.error("The app has no \(ToolFolder.toolName, privacy: .public) tool at \(tool, privacy: .public)")

            return
        }

        // On a Mac where no agent was copied yet, Application Support has no folder of
        // this build's: `StableLink` makes only the link's own.
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        } catch {
            logger.error("The folder of the zutto tool's link could not be made: \(error.localizedDescription, privacy: .public)")

            return
        }

        do throws(StableLink.Failure) {
            try StableLink.point(folder + "/" + ToolFolder.toolName, at: tool)
        } catch {
            logger.error("The link to the zutto tool could not be made: \(error.message, privacy: .public)")
        }
    }
}
