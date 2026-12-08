//
//  FileLayoutStore.swift
//  Hangar
//

import Foundation

/// Keeps the layout in a JSON file.
///
/// A file of an older version with tabs of this Mac that ran in sessions is read
/// without them (`SavedLayout.withoutThisMacsSessions`), and is first copied beside
/// itself as `layout.json.v2`, unless a copy is there already: the next save
/// replaces it, and nothing of it is lost without a copy.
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
            keepCopy(of: data, beside: file)
        }

        return upgraded.layout
    }

    /// Writes a copy of a layout that is read with less than it holds beside it, as
    /// `layout.json.v2`. One that is there already is the older, and is kept.
    private static func keepCopy(of data: Data, beside file: URL) {
        let copy = file.appendingPathExtension(Self.copyExtension)

        guard !FileManager.default.fileExists(atPath: copy.path) else {
            return
        }

        try? data.write(to: copy, options: .withoutOverwriting)
    }

    /// What the copy of a layout from before the catalog adds to its name.
    static let copyExtension = "v2"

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
