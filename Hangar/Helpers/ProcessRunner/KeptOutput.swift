//
//  KeptOutput.swift
//  Hangar
//

import Foundation

/// A file that takes what a program prints, for the person alone, until it is read:
/// where `ProcessRunner` has a program print in place of a pipe. It also holds what a
/// program is given to read, for the same reason.
nonisolated struct KeptOutput {
    /// What the program is handed to write to.
    let handle: FileHandle

    private let file: URL

    init() throws(ProcessRunError) {
        let file = FileManager.default.temporaryDirectory.appending(path: "hangar-output-\(UUID().uuidString)")
        let onlyThePerson: [FileAttributeKey: Any] = [.posixPermissions: 0o600]

        guard
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: onlyThePerson),
            let handle = try? FileHandle(forWritingTo: file)
        else {
            try? FileManager.default.removeItem(at: file)

            throw .failed(reason: "There was nowhere to keep what it prints.")
        }

        self.file = file
        self.handle = handle
    }

    /// A file that holds `data`, for a program to read.
    init(holding data: Data) throws(ProcessRunError) {
        try self.init()

        do {
            try handle.write(contentsOf: data)
        } catch {
            discard()

            throw .failed(reason: error.localizedDescription)
        }
    }

    /// The file opened again from its start, for a program to read.
    func reader() throws(ProcessRunError) -> FileHandle {
        do {
            return try FileHandle(forReadingFrom: file)
        } catch {
            throw .failed(reason: error.localizedDescription)
        }
    }

    /// What was printed so far.
    func read() throws(ProcessRunError) -> Data {
        do {
            return try Data(contentsOf: file)
        } catch {
            throw .failed(reason: error.localizedDescription)
        }
    }

    /// Closes the file and removes it.
    func discard() {
        try? handle.close()
        try? FileManager.default.removeItem(at: file)
    }
}
