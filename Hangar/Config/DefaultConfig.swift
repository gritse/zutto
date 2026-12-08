//
//  DefaultConfig.swift
//  Hangar
//

import Foundation

/// The config Hangar writes where there is none, when the person asks to edit it: a few
/// lines on how it is written, and the settings reference. It sets nothing, so every
/// setting keeps its default.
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

    /// Whether the lines are the header alone, as Hangar wrote it, blank lines aside.
    static func isHeader(_ lines: [Substring]) -> Bool {
        let given = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let own = header.split(whereSeparator: \.isNewline)

        return given.map { $0.trimmingCharacters(in: .whitespaces) } == own.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Writes the default config where there is no file, and leaves a file that is there
    /// as it is, also one a link leads to. A link that leads nowhere is an error.
    ///
    /// - Returns: Whether it wrote one.
    @discardableResult
    static func writeIfMissing(to file: URL) throws(ConfigFileError) -> Bool {
        let target = try ConfigFile.target(of: file)

        guard !FileManager.default.fileExists(atPath: target.path) else {
            return false
        }

        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: target, options: .withoutOverwriting)
        } catch CocoaError.fileWriteFileExists {
            return false
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }

        return true
    }
}
