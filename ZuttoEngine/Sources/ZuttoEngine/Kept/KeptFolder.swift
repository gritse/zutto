//
//  KeptFolder.swift
//  ZuttoEngine
//

internal import Foundation

/// The engine's files in a folder of the phone's, which is in no backup. The folder
/// carries the mark, as a file that is written anew loses its own.
struct KeptFolder: KeptFiling {
    let folder: URL

    func read(_ file: KeptFile) throws -> Data? {
        try read(named: file.name)
    }

    func write(_ data: Data, to file: KeptFile) throws {
        try write(data, named: file.name, options: .atomic)
    }

    func readList(of machine: Machine.ID) throws -> Data? {
        try read(named: Self.listName(of: machine))
    }

    /// The names and folders in a list are locked with the phone.
    func writeList(_ data: Data, of machine: Machine.ID) throws {
        try write(data, named: Self.listName(of: machine), options: [.atomic, .completeFileProtection])
    }

    func removeList(of machine: Machine.ID) throws {
        do {
            try FileManager.default.removeItem(at: folder.appending(path: Self.listName(of: machine)))
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }

    private static func listName(of machine: Machine.ID) -> String {
        "list-\(machine.rawValue).json"
    }

    private func read(named name: String) throws -> Data? {
        do {
            return try Data(contentsOf: folder.appending(path: name))
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        }
    }

    private func write(_ data: Data, named name: String, options: Data.WritingOptions) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var folder = folder
        var values = URLResourceValues()

        values.isExcludedFromBackup = true

        try folder.setResourceValues(values)
        try data.write(to: folder.appending(path: name), options: options)
    }

    func setAside(_ file: KeptFile) throws {
        let place = folder.appending(path: file.name)

        guard FileManager.default.fileExists(atPath: place.path) else {
            return
        }

        try FileManager.default.moveItem(at: place, to: freeName(beside: place))
    }

    /// A name beside a file that nothing has yet: the file's, then `.unreadable`, and a
    /// number from the second one on.
    private func freeName(beside place: URL) -> URL {
        var number = 1
        var name = place.appendingPathExtension("unreadable")

        while FileManager.default.fileExists(atPath: name.path) {
            number += 1
            name = place.appendingPathExtension("unreadable-\(number)")
        }

        return name
    }
}
