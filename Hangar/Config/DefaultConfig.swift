//
//  DefaultConfig.swift
//  Hangar
//

import Foundation

/// The config Hangar writes where there is none: a few lines on how it is written, and
/// the settings reference. It sets nothing, so every setting keeps its default.
nonisolated enum DefaultConfig {
    static let header = """
        # Hangar's config. Each line is `key = value`, as in Ghostty's config, and a line
        # that starts with `#` is a comment. Hangar ▸ Settings… (⌘,) opens this file, and
        # Reload Configuration (⇧⌘,) reads it again after a change.

        """

    /// The whole file.
    static var text: String {
        ConfigReference.replacingSection(in: header)
    }

    /// Writes the default config into the file when there is no file there, and leaves a
    /// file that is there as it is.
    ///
    /// - Returns: Whether it wrote one.
    @discardableResult
    static func writeIfMissing(to file: URL) throws -> Bool {
        guard !FileManager.default.fileExists(atPath: file.path) else {
            return false
        }

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)

        do {
            try Data(text.utf8).write(to: file, options: .withoutOverwriting)
        } catch CocoaError.fileWriteFileExists {
            return false
        }

        return true
    }
}
