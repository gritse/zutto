//
//  StartDirectoryTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// Where a restored shell starts. The file system is replaced by closures, except in the
/// last tests, which look at a temporary folder they create and remove.
struct StartDirectoryTests {
    /// How long a check may take in the tests where it answers at once: far longer
    /// than a busy Mac takes to get to it. With the usual second, a test run that
    /// keeps every core busy at its start has the limit decide first.
    private static let patience = Duration.seconds(60)

    @Test func savedDirectoryThatIsStillThereIsUsed() async {
        let directory = await StartDirectory.resolve("/saved", fallback: "/home", limit: Self.patience) { _ in true }

        #expect(directory == "/saved")
    }

    @Test func savedDirectoryThatIsGoneFallsBack() async {
        let directory = await StartDirectory.resolve("/saved", fallback: "/home", limit: Self.patience) { _ in false }

        #expect(directory == "/home")
    }

    /// The check stays unanswered until the test lets it go, which is after the
    /// directory was decided: so the limit decided it, and nothing waited for the
    /// volume. No time is measured, which a busy Mac would stretch.
    @Test func directoryThatDoesNotAnswerInTimeFallsBack() async {
        let volumeAnswers = DispatchSemaphore(value: 0)

        let directory = await StartDirectory.resolve("/saved", fallback: "/home", limit: .milliseconds(50)) { _ in
            // A volume that does not answer, and then says yes.
            volumeAnswers.wait()

            return true
        }

        #expect(directory == "/home")

        volumeAnswers.signal()
    }

    @Test func checkIsAskedAboutTheSavedDirectory() async {
        let directory = await StartDirectory.resolve("/saved", fallback: "/home", limit: Self.patience) { $0 == "/saved" }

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
