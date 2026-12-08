//
//  ConfigFileOpener.swift
//  Hangar
//

import AppKit
import os
import UniformTypeIdentifiers

/// Opens a config file in the person's text editor: the app the system opens plain text
/// with, as Ghostty's `open -t` does. The file has no extension, so the app for its own
/// type would be whatever opens any data, or none.
enum ConfigFileOpener {
    private nonisolated static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Config")

    static func open(_ file: URL) {
        guard let editor = NSWorkspace.shared.urlForApplication(toOpen: .plainText) else {
            if !NSWorkspace.shared.open(file) {
                logger.error("The config could not be opened: no app opens plain text")
            }

            return
        }

        NSWorkspace.shared.open([file], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error {
                logger.error("The config could not be opened: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
