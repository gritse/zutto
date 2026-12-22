//
//  ConfigFile.swift
//  Zutto
//

import Foundation

/// Writes Zutto's config file where it is, which may be a symbolic link, as in a setup
/// of dotfiles: what is written goes to the file the link points to, and the link
/// stays. A link to nothing is never replaced by a file.
nonisolated enum ConfigFile {
    /// The file a write goes to: the file itself, or the one its links lead to, as the
    /// system follows them. The file need not be there, but a link must lead to one.
    static func target(of file: URL) throws(ConfigFileError) -> URL {
        if let resolved = realpath(file.path, nil) {
            defer {
                free(resolved)
            }

            return URL(filePath: String(cString: resolved))
        }

        guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: file.path) else {
            return file
        }

        let target = URL(fileURLWithPath: destination, relativeTo: file.deletingLastPathComponent()).standardizedFileURL

        throw .danglingLink(path: file.path, target: target.path)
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

    // MARK: Changing settings in place

    /// Makes the changes in the file, or the file its links lead to: read now and
    /// written at once, so that what an editor saved a moment ago stays. Changes that
    /// change nothing write nothing. Where there is no file, the default config is
    /// written with the changes in it.
    static func edit(_ file: URL, _ edits: [ConfigEdit]) throws(ConfigFileError) {
        let target = try target(of: file)
        let data = try contents(of: target)

        guard let edited = edited(data, by: edits) else {
            return
        }

        do {
            if data == nil {
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try edited.write(to: target, options: .withoutOverwriting)
            } else {
                try replace(target, with: edited)
            }
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }
    }

    /// A config's bytes with the changes made, in order, or `nil` when they change
    /// nothing. No bytes are a config that is not there: the default one is changed.
    static func edited(_ data: Data?, by edits: [ConfigEdit]) -> Data? {
        let original = data ?? Data(DefaultConfig.text.utf8)
        var lines = ConfigFileLines(original)

        for edit in edits {
            lines.apply(edit)
        }

        return lines.data == original ? nil : lines.data
    }

    /// The file's bytes, or `nil` when there is no file. One that is there and cannot be
    /// read is an error, never a missing one, which would be written over.
    private static func contents(of file: URL) throws(ConfigFileError) -> Data? {
        do {
            return try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw .unreadable(reason: error.localizedDescription)
        }
    }

    /// Puts the bytes in the file's place at once and whole. The file keeps what belongs
    /// to it beside its bytes: its permissions, its access list, its Finder tags and the
    /// date it was made, which a plain atomic write drops. A file the person made
    /// read-only stays as it is, although its folder would let it be replaced.
    private static func replace(_ file: URL, with data: Data) throws {
        guard FileManager.default.isWritableFile(atPath: file.path) else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: file.path])
        }

        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: file, create: true)

        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let new = folder.appending(path: file.lastPathComponent)

        try data.write(to: new)
        _ = try FileManager.default.replaceItemAt(file, withItemAt: new)
    }
}
