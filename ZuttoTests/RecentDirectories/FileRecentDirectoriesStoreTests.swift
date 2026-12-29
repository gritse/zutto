//
//  FileRecentDirectoriesStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The file of the recent directories, in a folder of the test's own.
struct FileRecentDirectoriesStoreTests {
    private let folder: TemporaryFolder
    private let store: FileRecentDirectoriesStore

    init() throws {
        folder = try TemporaryFolder()
        store = FileRecentDirectoriesStore(file: folder.url.appending(path: "Zutto/recent-directories.json"), home: "/Users/me")
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: store.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: store.file)
    }

    @Test func withoutAFileThereAreNone() throws {
        #expect(try store.load().isEmpty)
    }

    @Test func whatIsSavedIsReadAgainInItsOrder() throws {
        let directories = [RecentDirectory(machine: "Playground", path: "/srv/api"), RecentDirectory(path: "/Users/me/Übung \"1\"")]

        try store.save(directories)

        #expect(try store.load() == directories)
    }

    @Test func theFormatIsTheOneThatIsKept() throws {
        try write(#"{"directories":[{"path":"/Users/me/work"},{"machine":"Playground","path":"/srv/api"}],"version":1}"#)

        #expect(try store.load() == [RecentDirectory(path: "/Users/me/work"), RecentDirectory(machine: "Playground", path: "/srv/api")])
    }

    @Test func aDamagedFileIsUnreadable() throws {
        try write(#"{"version":1,"directories":7}"#)

        do {
            _ = try store.load()
            Issue.record("It was read.")
        } catch {
            guard case .unreadable = error else {
                Issue.record("\(error)")

                return
            }
        }
    }

    @Test func aFileOfANewerZuttoIsLeftAlone() throws {
        try write(#"{"version":2,"places":[]}"#)

        #expect(throws: RecentDirectoriesError.inaccessible(reason: "It was written by a newer version of Zutto.")) {
            try store.load()
        }
    }

    @Test func aDirectoryIsThereAndAFileOrNothingIsNot() async throws {
        let file = folder.url.appending(path: "file")

        try Data().write(to: file)

        #expect(await store.isThere(folder.url.path))
        #expect(await !store.isThere(file.path))
        #expect(await !store.isThere(folder.url.path + "/gone"))
        #expect(await store.resolved("/tmp/") == "/private/tmp")
    }

    /// The system tells a shell's directory with its links followed, `/private/tmp` for
    /// `/tmp`, and this has to say the same.
    @Test func linksAreFollowedAsTheSystemDoes() throws {
        let real = folder.url.appending(path: "real")
        let link = folder.url.appending(path: "link")

        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        #expect(FileRecentDirectoriesStore.resolved("/tmp") == "/private/tmp")
        #expect(FileRecentDirectoriesStore.resolved("/tmp/") == "/private/tmp")
        #expect(FileRecentDirectoriesStore.resolved(link.path) == FileRecentDirectoriesStore.resolved(real.path))
        #expect(FileRecentDirectoriesStore.resolved("/no/such/place") == "/no/such/place")
    }
}
