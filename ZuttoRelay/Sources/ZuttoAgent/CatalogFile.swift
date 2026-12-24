//
//  CatalogFile.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The catalog on disk (`CatalogPlace.file`), with the number of its format
/// (`CatalogFileContents`). Only the agent that holds the lock (`CatalogLock`)
/// writes it.
///
/// It is written whole, as one line of JSON, into a file beside it that is flushed
/// to the disk itself (`F_FULLFSYNC` on macOS, which a plain `fsync` leaves in the drive's
/// cache) and then renamed over it, so that the file is always one whole catalog,
/// the old or the new. The catalog it replaces is kept as `catalog.json.old`, a way
/// back from a file that was damaged after all. A file that cannot be read, or has
/// a format this agent does not know, is an error and is never written over: a
/// crash is better than a guess, and a newer agent's catalog is not lost to an
/// older one. No file is a new, empty catalog (`Catalog.empty()`).
///
/// ```
/// {"folders":[…],"format":3,"id":"6B1F…","order":[…],"revision":12,"sessions":[…],"splits":[…],"workspaces":[…]}
/// ```
///
/// What the file keeps grows only with `format`: an older agent would read a field
/// it does not know and write the catalog without it. Format 2 (0.1.4) added
/// `splits`, and format 3 (0.1.6) `folders`, the `folder` a workspace or a folder is in
/// and `order`, the ids of both in one order, which is left out without folders; a file
/// of format 1 or 2 is read as a catalog without what came after it, and written as
/// format 3 at the next change. Folders and an order that do not fit together, as in a
/// file that was edited, lose nothing (`Catalog.arranged`): the order says what it can.
nonisolated struct CatalogFile: Sendable {
    /// Why the catalog could not be read or written.
    nonisolated enum Failure: Error, Equatable {
        /// The file is not a catalog this agent can read.
        case unreadable

        /// The file is a catalog of another format.
        case unknownFormat(Int)

        /// The system refused to write it, with its error.
        case cannotWrite(Int32)

        /// Its folder, or one it is in, could not be made, with the system's error.
        case cannotMakeFolder(Int32)

        /// Why, in words, with the paths of the place it is about.
        func reason(at place: CatalogPlace) -> String {
            switch self {
            case .unreadable:
                "the catalog \(place.file) cannot be read"

            case .unknownFormat(let format):
                "the catalog \(place.file) is of format \(format), which this agent does not read (it reads \(CatalogFile.formatsRead.lowerBound) to \(CatalogFile.formatsRead.upperBound))"

            case .cannotWrite(let error):
                "the catalog \(place.file) cannot be written: \(String(cString: strerror(error)))"

            case .cannotMakeFolder(let error):
                "the catalog's folder \(place.folder) cannot be made: \(String(cString: strerror(error)))"
            }
        }
    }

    /// The format this agent writes.
    static let format = 3

    /// The formats this agent reads: its own, and those before it, whose
    /// catalogs are its own without what came later.
    static let formatsRead = 1...format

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

        guard Self.formatsRead.contains(contents.format) else {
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

        if let error = Self.makeFolder(place.folder) {
            throw .cannotMakeFolder(error)
        }

        if let error = Self.replace(place.file, in: place.folder, with: Array(data) + [UInt8(ascii: "\n")], keepingOld: true) {
            throw .cannotWrite(error)
        }
    }

    /// Writes bytes over a file of the catalog's folder, as the catalog itself is
    /// written: into a file beside it, the user's alone from the start, that is
    /// flushed to the disk and then renamed over it, so that the file is always
    /// whole, the old or the new. Returns the system's error when it could not.
    ///
    /// - Parameter keepingOld: Whether what it replaces is kept beside it as `.old`.
    static func replace(_ path: String, in folder: String, with bytes: [UInt8], keepingOld: Bool = false) -> Int32? {
        let written = path + ".new"

        if let error = write(bytes, to: written) {
            unlink(written)

            return error
        }

        if keepingOld {
            keep(path, as: path + ".old")
        }

        guard rename(written, path) == 0 else {
            let error = errno

            unlink(written)

            return error
        }

        flush(folder: folder)

        return nil
    }

    /// Makes a folder, and each folder it is in that is not there, for the user
    /// alone; returns the system's error when one cannot be made.
    private static func makeFolder(_ path: String) -> Int32? {
        var made = ""

        for name in path.split(separator: "/") {
            made += "/" + name

            var status = stat()

            // Whatever is there already: what is not a folder fails what follows.
            if stat(made, &status) == 0 {
                continue
            }

            if mkdir(made, 0o700) != 0, errno != EEXIST {
                return errno
            }
        }

        return nil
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
            let count = bytes[offset...].withUnsafeBytes { Platform.write(descriptor, $0.baseAddress, $0.count) }

            if count < 0 && errno == EINTR {
                continue
            }

            guard count > 0 else {
                return count == 0 ? EIO : errno
            }

            offset += count
        }

        // A drive may keep what `fsync` flushed in its cache: on macOS the full
        // flush asks it to write it (`Platform.flush`).
        return Platform.flush(descriptor)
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
