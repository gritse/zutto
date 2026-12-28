//
//  TestNetwork.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation

/// A network before a test's `sshd` that is slow, or fails, when it is told to:
/// `Tools/test-network.py`, which says what it can do. It ends when nobody holds this any
/// more, as its input ends then, also when the test's process dies.
nonisolated final class TestNetwork: Sendable {
    let port: Int

    private let folder = FileManager.default.temporaryDirectory.appending(path: "zutto-engine-network-\(UUID().uuidString.prefix(8))")
    private let input = Pipe()
    private let output = Pipe()

    init(before sshd: TestSSHD) throws {
        port = try TestSSHD.freePort()

        let runner = Process()

        runner.executableURL = URL(filePath: "/usr/bin/python3")
        runner.arguments = [Self.script.path, folder.path, "\(port)", "\(sshd.port)"]
        runner.standardInput = input
        runner.standardOutput = output
        runner.standardError = FileHandle.nullDevice

        try runner.run()

        guard hears("leads to") else {
            throw TestSSHD.Failure(what: "the network did not start")
        }
    }

    deinit {
        try? input.fileHandleForWriting.close()
    }

    private static let script = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Tools/test-network.py")

    /// Has it do something from now on, `slow 20 50000` as an example, and waits until it does.
    func become(_ words: String) throws {
        try input.fileHandleForWriting.write(contentsOf: Data((words + "\n").utf8))

        guard hears(" " + words + "\n") else {
            throw TestSSHD.Failure(what: "the network does not do '\(words)'")
        }
    }

    /// Reads what it prints until it said something. It answers at once.
    private func hears(_ words: String) -> Bool {
        var said = ""

        while true {
            let data = output.fileHandleForReading.availableData

            guard !data.isEmpty else {
                return false
            }

            said += String(decoding: data, as: UTF8.self)

            if said.contains(words) {
                return true
            }
        }
    }
}
#endif
