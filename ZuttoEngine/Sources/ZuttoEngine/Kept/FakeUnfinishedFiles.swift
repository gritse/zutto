//
//  FakeUnfinishedFiles.swift
//  ZuttoEngine
//

internal import Foundation

/// What is not finished, in memory, which fails when a test says so. The messages' files are in
/// a folder of its own, which goes with it.
final class FakeUnfinishedFiles: UnfinishedFiling {
    /// What the file says.
    var data: Data?

    /// What was set aside, in the order it was.
    private(set) var setAside: [Data] = []

    /// The names of the messages' files that were set aside with it.
    private(set) var filesSetAside: [String] = []

    /// How often the file was written.
    private(set) var writes = 0

    /// Whether the file is not handed out, as while the phone is locked.
    var isClosed = false

    /// Whether writing fails, as on a full disk.
    var failsToWrite = false

    /// Whether nothing can be moved out of the way.
    var failsToSetAside = false

    let outlivesTheRun = false
    let messageFiles = MessageFiles(folder: FileManager.default.temporaryDirectory.appending(path: "Zutto-\(UUID().uuidString)", directoryHint: .isDirectory))

    isolated deinit {
        try? FileManager.default.removeItem(at: messageFiles.folder)
    }

    func readUnfinished() throws -> Data? {
        guard !isClosed else {
            throw Failure()
        }

        return data
    }

    func writeUnfinished(_ data: Data) throws {
        guard !failsToWrite, !isClosed else {
            throw Failure()
        }

        self.data = data
        isUnfinishedBehind = false
        writes += 1
    }

    private(set) var isUnfinishedBehind = false

    func markUnfinishedBehind() throws {
        isUnfinishedBehind = data != nil
    }

    func setUnfinishedAside() throws {
        guard !failsToSetAside else {
            throw Failure()
        }

        if let data {
            setAside.append(data)
        }

        data = nil
        isUnfinishedBehind = false
        filesSetAside += (try? FileManager.default.contentsOfDirectory(atPath: messageFiles.folder.path)) ?? []
        messageFiles.tidy(keeping: [])
    }

    nonisolated struct Failure: Error {}
}
