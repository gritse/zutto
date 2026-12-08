//
//  GhosttyConfigImporter+Reading.swift
//  Hangar
//

import Foundation

// Reading Ghostty's config files. Ghostty reads several, and a file can pull in others
// with `config-file`.

extension GhosttyConfigImporter {
    /// The lines of every Ghostty config file, comments and all, but for its
    /// `config-file` lines, which are followed: the files they name are read too.
    ///
    /// The order is Ghostty's: every default file first, and then the files they pull
    /// in with `config-file`, in the order they are named, so that an included file
    /// still wins over a default file (`src/config/Config.zig` 4065-4071 at `4344d66`).
    /// A file that was read already is not read again, which ends a circle of files.
    ///
    /// - Returns: The lines, and how many files named with `config-file` were left
    ///   unread, as no more than `GhosttyConfigFiles.maxFiles` are read.
    func ghosttyLines() -> (lines: [String], filesNotRead: Int) {
        var lines: [String] = []
        var files = ghostty.configs
        var read: Set<URL> = []
        var next = 0

        while next < files.count, next < GhosttyConfigFiles.maxFiles {
            let file = files[next].standardizedFileURL

            next += 1

            guard read.insert(file).inserted, let (own, included) = Self.contents(of: file) else {
                continue
            }

            files += included
            lines += own
        }

        return (lines, files.count - next)
    }

    /// The lines of one file without its `config-file` lines, and the files those name.
    /// `nil` for a file that is missing or cannot be read.
    private static func contents(of file: URL) -> (lines: [String], included: [URL])? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return nil
        }

        var lines: [String] = []
        var included: [URL] = []

        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            guard let setting = ConfigLine(line), setting.key == "config-file" else {
                lines.append(String(line))

                continue
            }

            if let url = includedFile(setting.value, from: file) {
                included.append(url)
            }
        }

        return (lines, included)
    }

    /// The file a `config-file` value names. A leading `?` marks a file that may be
    /// missing, and a relative path starts at the folder of the file that names it.
    private static func includedFile(_ value: String, from file: URL) -> URL? {
        var path = value

        if path.hasPrefix("?") {
            path.removeFirst()
        }

        guard !path.isEmpty else {
            return nil
        }

        let expanded = (path as NSString).expandingTildeInPath

        return URL(fileURLWithPath: expanded, relativeTo: file.deletingLastPathComponent()).standardizedFileURL
    }
}
