//
//  ConfigFile.swift
//  Hangar
//

import Foundation

/// Writes Hangar's config file where it is, which may be a symbolic link, as in a setup
/// of dotfiles: what is written goes to the file the link points to, and the link
/// stays. A link to nothing is never replaced by a file.
nonisolated enum ConfigFile {
    /// How many links in a row are followed at most.
    private static let maxLinks = 16

    /// The file a write goes to: the file itself, or the one its links lead to. The file
    /// need not be there, but a link must lead to one.
    static func target(of file: URL) throws(ConfigFileError) -> URL {
        var target = file.standardizedFileURL
        var links = 0

        while links < maxLinks, let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: target.path) {
            target = URL(fileURLWithPath: destination, relativeTo: target.deletingLastPathComponent()).standardizedFileURL
            links += 1
        }

        guard links == 0 || FileManager.default.fileExists(atPath: target.path) else {
            throw .danglingLink(path: file.path, target: target.path)
        }

        return target
    }

    /// Writes the text over the file, or the file its links lead to, at once and whole.
    static func write(_ text: String, to file: URL) throws(ConfigFileError) {
        let target = try target(of: file)

        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: target, options: .atomic)
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }
    }
}
