//
//  FileRecentDirectoriesStore.swift
//  Zutto
//

import Foundation

/// Keeps the recent directories in a JSON file (`RecentDirectoriesFile`). A damaged file
/// and a link at its place are replaced by the next save: unlike the layout, the list
/// makes itself again.
struct FileRecentDirectoriesStore: RecentDirectoriesStoring {
    /// The file. The app takes it from `StorageLocations`.
    let file: URL

    let home: String

    /// - Parameter home: This Mac's home folder. The app leaves it out, for the one of
    ///   the account it runs as.
    init(file: URL, home: String = UserAccount.current.home) {
        self.file = file
        self.home = Self.resolved(home)
    }

    func load() throws(RecentDirectoriesError) -> [RecentDirectory] {
        guard FileManager.default.fileExists(atPath: file.path) else {
            return []
        }

        let data: Data

        do {
            data = try Data(contentsOf: file)
        } catch {
            throw .inaccessible(reason: error.localizedDescription)
        }

        // The version is read on its own first: a newer list may not decode as this one.
        if let version = try? JSONDecoder().decode(VersionOnly.self, from: data).version,
           version > RecentDirectoriesFile.currentVersion {
            throw .inaccessible(reason: "It was written by a newer version of Zutto.")
        }

        do {
            return try JSONDecoder().decode(RecentDirectoriesFile.self, from: data).directories
        } catch {
            throw .unreadable(reason: error.localizedDescription)
        }
    }

    func save(_ directories: [RecentDirectory]) throws(RecentDirectoriesError) {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]

        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            try encoder.encode(RecentDirectoriesFile(directories: directories)).write(to: file, options: .atomic)
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }
    }

    func resolved(_ path: String) async -> String {
        await Task.detached {
            Self.resolved(path)
        }.value
    }

    /// The same look, with the same limit, by which a shell of the old view starts there
    /// or at home.
    func isThere(_ path: String) async -> Bool {
        await StartDirectory.resolve(path, fallback: "") == path
    }

    /// A path as the system tells the directory of a process that is in it: `/tmp` is
    /// `/private/tmp`. Foundation's own way to follow links takes `/private` away again.
    /// A path that leads nowhere stays as it is.
    nonisolated static func resolved(_ path: String) -> String {
        guard let real = realpath(path, nil) else {
            return path
        }

        defer {
            free(real)
        }

        return String(cString: real)
    }

    /// The one key of the file that every version can read.
    private struct VersionOnly: Decodable {
        let version: Int
    }
}
