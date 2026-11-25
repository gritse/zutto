//
//  TemporaryFolder.swift
//  HangarTests
//

import Foundation

/// A folder of its own for one test, inside the system's temporary folder. It is there
/// from the moment it is created, and is removed, with everything in it, when the test
/// that holds it ends.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "HangarTests-\(UUID().uuidString)")

        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
