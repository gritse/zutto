//
//  ConfigFileOpener.swift
//  Hangar
//

import AppKit
import UniformTypeIdentifiers

/// Opens a config file in the person's text editor: the app the system opens plain text
/// with, as Ghostty's `open -t` does. The file has no extension, so the app for its own
/// type would be whatever opens any data, or none.
struct ConfigFileOpener {
    /// The app that opens plain text, or `nil` when the Mac has none.
    var editor: () -> URL?

    /// Opens the file in the app, and throws when it does not.
    var openWith: (_ file: URL, _ app: URL) async throws -> Void

    /// The system's own: Launch Services and `NSWorkspace`.
    static let live = ConfigFileOpener {
        NSWorkspace.shared.urlForApplication(toOpen: .plainText)
    } openWith: { file, app in
        _ = try await NSWorkspace.shared.open([file], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    func open(_ file: URL) async throws(ConfigFileError) {
        guard let app = editor() else {
            throw .noEditor
        }

        do {
            try await openWith(file, app)
        } catch {
            throw .notOpened(reason: error.localizedDescription)
        }
    }
}
