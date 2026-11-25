//
//  StartDirectoryTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// Where a restored shell starts. The file system is replaced by closures, except in the
/// last tests, which look at a temporary folder they create and remove.
struct StartDirectoryTests {
    @Test func savedDirectoryThatIsStillThereIsUsed() async {
        let directory = await StartDirectory.resolve("/saved", fallback: "/home") { _ in true }

        #expect(directory == "/saved")
    }

    @Test func savedDirectoryThatIsGoneFallsBack() async {
        let directory = await StartDirectory.resolve("/saved", fallback: "/home") { _ in false }

        #expect(directory == "/home")
    }

    @Test func directoryThatDoesNotAnswerInTimeFallsBack() async {
        let start = ContinuousClock.now

        let directory = await StartDirectory.resolve("/saved", fallback: "/home", limit: .milliseconds(50)) { _ in
            // A volume that takes its time, and then says yes.
            Thread.sleep(forTimeInterval: 1)

            return true
        }

        #expect(directory == "/home")
        #expect(ContinuousClock.now - start < .milliseconds(700))
    }

    @Test func checkIsAskedAboutTheSavedDirectory() async {
        let directory = await StartDirectory.resolve("/saved", fallback: "/home") { $0 == "/saved" }

        #expect(directory == "/saved")
    }

    @Test func realFolderCountsAsADirectoryAndAFileDoesNot() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "HangarTests-\(UUID().uuidString)")
        let file = folder.appending(path: "file.txt")

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("text".utf8).write(to: file)

        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        #expect(StartDirectory.isDirectory(folder.path))
        #expect(!StartDirectory.isDirectory(file.path))
        #expect(!StartDirectory.isDirectory(folder.appending(path: "missing").path))
    }
}
