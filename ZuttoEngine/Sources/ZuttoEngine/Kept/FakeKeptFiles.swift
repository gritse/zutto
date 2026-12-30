//
//  FakeKeptFiles.swift
//  ZuttoEngine
//

internal import Foundation

/// Files in memory, which fail when a test says so.
final class FakeKeptFiles: KeptFiling {
    /// What each file says.
    var files: [KeptFile: Data]

    /// What is kept of each machine's list.
    var lists: [Machine.ID: Data] = [:]

    /// How the terminals look, as it is kept.
    var look: Data?

    /// Whether that is not handed out.
    var isLookClosed = false

    /// Whether the person wants to be told, as it is kept, and whether that is not handed out.
    var push: Data?
    var isPushClosed = false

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

    func readLook() throws -> Data? {
        guard !isLookClosed else {
            throw Failure()
        }

        return look
    }

    func writeLook(_ data: Data) throws {
        guard !failsToWrite else {
            throw Failure()
        }

        look = data
    }

    func readPush() throws -> Data? {
        guard !isPushClosed else {
            throw Failure()
        }

        return push
    }

    func writePush(_ data: Data) throws {
        guard !failsToWrite else {
            throw Failure()
        }

        push = data
    }

    func setAside(_ file: KeptFile) throws {
        guard !failsToSetAside else {
            throw Failure()
        }

        if let data = files.removeValue(forKey: file) {
            setAside.append((file, data))
        }
    }

    func readList(of machine: Machine.ID) throws -> Data? {
        lists[machine]
    }

    func writeList(_ data: Data, of machine: Machine.ID) throws {
        guard !failsToWrite else {
            throw Failure()
        }

        lists[machine] = data
    }

    func removeList(of machine: Machine.ID) throws {
        lists[machine] = nil
    }

    nonisolated struct Failure: Error {}
}
