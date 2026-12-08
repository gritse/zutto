//
//  FileLayoutStore.swift
//  Hangar
//

import Foundation

/// Keeps the layout in a JSON file.
///
/// A file with tabs of this Mac that ran in sessions, as a Hangar from before the
/// catalog writes it, is read without them (`SavedLayout.withoutThisMacsSessions`),
/// and is first copied beside itself as `layout.json.v2` (the layout of 0.5, whatever
/// its version), or `layout.json.v2.1`, `.v2.2` and on when a copy with other content
/// is there: the next save replaces the file, and no tab goes without a copy. A file
/// that is copied already is not copied again. When no copy can be written, nothing is
/// read, and the file is left alone (`LayoutError.inaccessible`).
///
/// The file may be a symbolic link, as it is when a dotfiles manager such as stow puts
/// it in place. The link is followed, so the layout goes into the file it points to and
/// the link stays a link.
struct FileLayoutStore: LayoutStoring {
    /// How many links in a row are followed before giving up, which also ends a loop of links.
    private static let maxLinkDepth = 8

    /// The file, or a link to it. The app takes it from `StorageLocations`.
    let file: URL

    func load() throws(LayoutError) -> SavedLayout? {
        guard let file = target else {
            throw .inaccessible(reason: Self.endlessLinks)
        }

        guard FileManager.default.fileExists(atPath: file.path) else {
            return nil
        }

        do {
            return try Self.read(file)
        } catch {
            // Only a damaged file is moved out of the way. One from a newer version, or
            // one that cannot be opened right now, is still good and stays where it is.
            if case .unreadable = error {
                Self.setAside(file)
            }

            throw error
        }
    }

    func save(_ layout: SavedLayout) throws(LayoutError) {
        guard let file = target else {
            throw .unwritable(reason: Self.endlessLinks)
        }

        let encoder = JSONEncoder()

        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            // An atomic write replaces whatever is at the path, which is why it must not be a link.
            try encoder.encode(layout).write(to: file, options: .atomic)
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }
    }

    private static let endlessLinks = "Its links lead in a circle, or there are too many of them to follow."

    /// The file the layout is really kept in: `file`, or what it links to. `nil` when
    /// the links do not end in a file within the depth that is followed. Writing then
    /// would replace a link with a file, so nothing is read and nothing is written.
    private var target: URL? {
        var url = file

        for _ in 0...Self.maxLinkDepth {
            guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) else {
                return url
            }

            // A relative link is relative to the real folder the link is in.
            let folder = url.deletingLastPathComponent().resolvingSymlinksInPath()
            url = URL(fileURLWithPath: destination, relativeTo: folder).standardizedFileURL
        }

        return nil
    }

    private static func read(_ file: URL) throws(LayoutError) -> SavedLayout {
        let data: Data

        do {
            data = try Data(contentsOf: file)
        } catch {
            throw .inaccessible(reason: error.localizedDescription)
        }

        // The version is read on its own first: a newer layout may not decode as this one.
        if let version = try? JSONDecoder().decode(VersionOnly.self, from: data).version,
           version > SavedLayout.currentVersion {
            throw .inaccessible(reason: "It was written by a newer version of Hangar.")
        }

        let layout: SavedLayout

        do {
            layout = try JSONDecoder().decode(SavedLayout.self, from: data)
        } catch {
            throw .unreadable(reason: error.localizedDescription)
        }

        let upgraded = layout.withoutThisMacsSessions()

        if upgraded.droppedAny {
            try keepCopy(of: data, beside: file)
        }

        return upgraded.layout
    }

    /// Writes a copy of a layout that is read with less than it holds beside it:
    /// `layout.json.v2`, or the first of `layout.json.v2.1`, `.v2.2`… that is free,
    /// unless one of them holds the same already.
    private static func keepCopy(of data: Data, beside file: URL) throws(LayoutError) {
        for number in 0..<Self.copiesAtMost {
            let copy = Self.copy(number, of: file)

            guard FileManager.default.fileExists(atPath: copy.path) else {
                do {
                    try data.write(to: copy, options: .withoutOverwriting)
                } catch {
                    throw .inaccessible(reason: "A copy of it could not be written before this Mac's sessions are taken out of it: \(error.localizedDescription)")
                }

                return
            }

            if (try? Data(contentsOf: copy)) == data {
                return
            }
        }

        throw .inaccessible(reason: "It has \(Self.copiesAtMost) copies beside it already, and this Mac's sessions are not taken out of it without one more.")
    }

    /// The copy of this number of a file: `.v2`, then `.v2.1` and on.
    static func copy(_ number: Int, of file: URL) -> URL {
        let first = file.appendingPathExtension(Self.copyExtension)

        return number == 0 ? first : first.appendingPathExtension(String(number))
    }

    /// What the copy of a layout from before the catalog adds to its name: it was
    /// 0.5's layout, version 1 or 2.
    static let copyExtension = "v2"

    /// How many copies are made at most.
    static let copiesAtMost = 100

    /// The one key of a saved layout that every version can read.
    private struct VersionOnly: Decodable {
        let version: Int
    }

    /// Moves a file that cannot be read out of the way, so the next save does not destroy it.
    private static func setAside(_ file: URL) {
        let aside = file.deletingPathExtension().appendingPathExtension("unreadable.json")

        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: file, to: aside)
    }
}
