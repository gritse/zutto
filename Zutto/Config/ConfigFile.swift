//
//  ConfigFile.swift
//  Zutto
//

import Foundation

/// Writes a file in Zutto's config folder, the config or `remotes.json`, where it is,
/// which may be a symbolic link, as in a setup of dotfiles: what is written goes to the
/// file the link points to, and the link stays. A link to nothing is never replaced by a file.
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

        // Links that go round, or a folder that may not be looked into.
        guard errno == ENOENT else {
            throw .unreadable(reason: String(cString: strerror(errno)))
        }

        var target = file
        var links = 0

        // No more than the system follows: `..` after a link is taken here as it is
        // written, which can lead back to where it began.
        while links < MAXSYMLINKS, let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: target.path) {
            let folder = target.deletingLastPathComponent().resolvingSymlinksInPath()

            target = URL(fileURLWithPath: destination, relativeTo: folder).standardizedFileURL
            links += 1
        }

        guard links == 0 else {
            throw .danglingLink(path: file.path, target: target.path)
        }

        return file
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

    /// How often the changes are made anew at most, when the file changes meanwhile.
    private static let tries = 5

    /// Makes the changes in the file, or the file its links lead to: read now and
    /// written at once, so that what an editor saved a moment ago stays. Changes that
    /// change nothing write nothing. Where there is no file, the default config is
    /// written with the changes in it.
    static func edit(_ file: URL, _ edits: [ConfigEdit]) throws(ConfigFileError) {
        try change(file) { edited($0, by: edits) }
    }

    /// Changes the file, or the file its links lead to: read now and written at once, so
    /// that what an editor saved a moment ago stays.
    ///
    /// - Parameter edited: The bytes the file is to have instead of those it has, which
    ///   are `nil` when there is no file. With `nil` nothing is written. Asked again when
    ///   the file changed meanwhile.
    static func change(_ file: URL, by edited: (Data?) -> Data?) throws(ConfigFileError) {
        for _ in 0..<tries {
            let target = try target(of: file)
            let data = try contents(of: target)

            guard let new = edited(data) else {
                return
            }

            do {
                if data == nil {
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try new.write(to: target, options: .withoutOverwriting)

                    return
                }

                if try replace(target, having: data, with: new) {
                    return
                }
            } catch {
                throw .unwritable(reason: error.localizedDescription)
            }

            // An editor saved the file meanwhile: the changes are made in what it saved.
        }

        throw .unwritable(reason: String(localized: "Another program keeps changing it."))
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
    /// to it beside its bytes: its access list, its Finder tags and the date it was made,
    /// which a plain atomic write drops, and its permissions. A file the person made
    /// read-only stays as it is, although its folder would let it be replaced.
    ///
    /// - Returns: Whether it did. It does not when the file has other bytes by now than
    ///   those the change was made in.
    private static func replace(_ file: URL, having original: Data?, with data: Data) throws -> Bool {
        guard FileManager.default.isWritableFile(atPath: file.path) else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: file.path])
        }

        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: file, create: true)

        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let new = folder.appending(path: file.lastPathComponent)

        try data.write(to: new)

        // Also when it is gone, as an editor may take it away and write it anew.
        guard (try? Data(contentsOf: file)) == original else {
            return false
        }

        _ = try FileManager.default.replaceItemAt(file, withItemAt: new)

        return true
    }
}
