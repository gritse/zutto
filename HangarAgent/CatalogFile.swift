//
//  CatalogFile.swift
//  Hangar Agent
//

import Darwin
import Foundation
import HangarRelay

/// The catalog on disk (`CatalogPlace.file`), with the number of its format
/// (`CatalogFileContents`). Only the agent that holds the lock (`CatalogLock`)
/// writes it.
///
/// It is written whole, as one line of JSON, into a file beside it that is flushed
/// to the disk itself (`F_FULLFSYNC`, which a plain `fsync` leaves in the drive's
/// cache) and then renamed over it, so that the file is always one whole catalog,
/// the old or the new. The catalog it replaces is kept as `catalog.json.old`, a way
/// back from a file that was damaged after all. A file that cannot be read, or has
/// a format this agent does not know, is an error and is never written over: a
/// crash is better than a guess, and a newer agent's catalog is not lost to an
/// older one. No file is a new, empty catalog (`Catalog.empty()`).
///
/// ```
/// {"format":1,"id":"6B1F…","revision":12,"sessions":[…],"workspaces":[…]}
/// ```
///
/// What the file keeps grows only with `format`: an older agent would read a field
/// it does not know and write the catalog without it.
nonisolated struct CatalogFile: Sendable {
    /// Why the catalog could not be read or written.
    nonisolated enum Failure: Error, Equatable {
        /// The file is not a catalog this agent can read.
        case unreadable

        /// The file is a catalog of another format.
        case unknownFormat(Int)

        /// The system refused to write it, with its error.
        case cannotWrite(Int32)
    }

    /// The format this agent reads and writes.
    static let format = 1

    let place: CatalogPlace

    /// The catalog in the file, or an empty one when there is no file.
    func read() throws(Failure) -> Catalog {
        try load().catalog
    }

    /// The catalog in the file, and whether there was none: then it is a new,
    /// empty catalog, which is not on the disk yet.
    func load() throws(Failure) -> (catalog: Catalog, isNew: Bool) {
        let data: Data

        do {
            data = try Data(contentsOf: URL(fileURLWithPath: place.file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return (.empty(), true)
        } catch {
            throw .unreadable
        }

        guard let contents = try? JSONDecoder().decode(CatalogFileContents.self, from: data) else {
            throw .unreadable
        }

        guard contents.format == Self.format else {
            throw .unknownFormat(contents.format)
        }

        return (contents.catalog, false)
    }

    /// Writes the catalog over the file, after it read the file there: one it
    /// cannot read is left as it is.
    func write(_ catalog: Catalog) throws(Failure) {
        _ = try read()

        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        guard let data = try? encoder.encode(CatalogFileContents(format: Self.format, catalog: catalog)) else {
            throw .cannotWrite(EINVAL)
        }

        try? FileManager.default.createDirectory(
            atPath: place.folder,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let written = place.file + ".new"

        if let error = Self.write(Array(data) + [UInt8(ascii: "\n")], to: written) {
            unlink(written)

            throw .cannotWrite(error)
        }

        Self.keep(place.file, as: place.file + ".old")

        guard rename(written, place.file) == 0 else {
            let error = errno

            unlink(written)

            throw .cannotWrite(error)
        }

        Self.flush(folder: place.folder)
    }

    /// Writes the bytes into a new file and flushes it to the disk; returns the
    /// system's error when it could not.
    private static func write(_ bytes: [UInt8], to path: String) -> Int32? {
        let descriptor = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o600)

        guard descriptor >= 0 else {
            return errno
        }

        defer {
            close(descriptor)
        }

        var offset = 0

        while offset < bytes.count {
            let count = bytes[offset...].withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }

            if count < 0 && errno == EINTR {
                continue
            }

            guard count > 0 else {
                return count == 0 ? EIO : errno
            }

            offset += count
        }

        // A drive may keep what `fsync` flushed in its cache; the full flush asks
        // it to write it, and a file system that cannot is flushed as it can.
        guard fcntl(descriptor, F_FULLFSYNC) != 0 else {
            return nil
        }

        return fsync(descriptor) == 0 ? nil : errno
    }

    /// Keeps the file as it is under a second name, before a new one is renamed
    /// over it: a link, so the two are the same bytes. Nothing to keep is no error.
    private static func keep(_ path: String, as kept: String) {
        unlink(kept)
        link(path, kept)
    }

    /// Flushes the folder, so that the rename is on the disk too.
    private static func flush(folder: String) {
        let descriptor = open(folder, O_RDONLY | O_CLOEXEC)

        guard descriptor >= 0 else {
            return
        }

        fsync(descriptor)
        close(descriptor)
    }
}
