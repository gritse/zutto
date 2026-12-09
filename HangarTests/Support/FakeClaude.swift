//
//  FakeClaude.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import HangarRelayTestSupport

/// A `claude` the test writes in a folder of its own: it says its process and its
/// child's, sleeps first when asked to, and prints the folder's `answer`.
enum FakeClaude {
    static func write(in folder: TemporaryFolder, sleeping: Int = 0, answer: String? = nil) throws -> String {
        let path = folder.url.path + "/claude"
        let script = """
            #!/bin/sh
            echo $$ > '\(folder.url.path)/pid'
            sleep \(sleeping) &
            echo $! > '\(folder.url.path)/child'
            wait
            cat '\(folder.url.path)/answer'

            """

        try script.write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        try (answer ?? "").write(toFile: folder.url.path + "/answer", atomically: true, encoding: .utf8)

        return path
    }

    /// Waits until the script and what it started are gone, and says so.
    static func expectGone(in folder: TemporaryFolder) async throws {
        for name in ["pid", "child"] {
            let text = try String(contentsOfFile: folder.url.path + "/" + name, encoding: .utf8)
            let pid = try #require(pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)))

            await waitUntil { kill(pid, 0) != 0 }

            #expect(kill(pid, 0) != 0, "\(name) \(pid) is left")
        }
    }
}
