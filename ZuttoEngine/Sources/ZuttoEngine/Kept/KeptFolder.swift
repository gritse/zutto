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
        do {
            return try Data(contentsOf: folder.appending(path: file.name))
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        }
    }

    func write(_ data: Data, to file: KeptFile) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var folder = folder
        var values = URLResourceValues()

        values.isExcludedFromBackup = true

        try folder.setResourceValues(values)
        try data.write(to: folder.appending(path: file.name), options: .atomic)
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
