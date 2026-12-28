//
//  KeptFolder+Unfinished.swift
//  ZuttoEngine
//

internal import Foundation

extension KeptFolder: UnfinishedFiling {
    private static let unfinishedName = "unfinished.json"

    var outlivesTheRun: Bool {
        true
    }

    var messageFiles: MessageFiles {
        MessageFiles(folder: folder.appending(path: "Messages", directoryHint: .isDirectory))
    }

    func readUnfinished() throws -> Data? {
        try read(named: Self.unfinishedName)
    }

    func writeUnfinished(_ data: Data) throws {
        try write(data, named: Self.unfinishedName, options: [.atomic, .completeFileProtection])
    }

    func setUnfinishedAside() throws {
        let places = [messageFiles.folder, folder.appending(path: Self.unfinishedName)]
        let suffix = freeSuffix(beside: places)

        for place in places where FileManager.default.fileExists(atPath: place.path) {
            try FileManager.default.moveItem(at: place, to: place.appendingPathExtension(suffix))
        }
    }
}
