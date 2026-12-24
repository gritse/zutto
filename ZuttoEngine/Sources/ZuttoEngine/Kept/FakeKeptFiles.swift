//
//  FakeKeptFiles.swift
//  ZuttoEngine
//

internal import Foundation

/// Files in memory, which fail when a test says so.
final class FakeKeptFiles: KeptFiling {
    /// What each file says.
    var files: [KeptFile: Data]

    /// What was set aside, in the order it was.
    private(set) var setAside: [(file: KeptFile, data: Data)] = []

    /// How often each file was written.
    private(set) var writes: [KeptFile: Int] = [:]

    /// The files that are not handed out, as when the system refuses.
    var closed: Set<KeptFile> = []

    /// Whether writing fails, as on a full disk.
    var failsToWrite = false

    /// Whether nothing can be moved out of the way.
    var failsToSetAside = false

    init(_ files: [KeptFile: Data] = [:]) {
        self.files = files
    }

    func read(_ file: KeptFile) throws -> Data? {
        guard !closed.contains(file) else {
            throw Failure()
        }

        return files[file]
    }

    func write(_ data: Data, to file: KeptFile) throws {
        guard !failsToWrite else {
            throw Failure()
        }

        files[file] = data
        writes[file, default: 0] += 1
    }

    func setAside(_ file: KeptFile) throws {
        guard !failsToSetAside else {
            throw Failure()
        }

        if let data = files.removeValue(forKey: file) {
            setAside.append((file, data))
        }
    }

    nonisolated struct Failure: Error {}
}
