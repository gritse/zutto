//
//  KeptFolder+Unfinished.swift
//  ZuttoEngine
//

internal import Foundation

extension KeptFolder: UnfinishedFiling {
    private static let unfinishedName = "unfinished.json"
    private static let behindName = "unfinished-behind.json"

    var outlivesTheRun: Bool {
        true
    }

    var messageFiles: MessageFiles {
        MessageFiles(folder: folder.appending(path: "Messages", directoryHint: .isDirectory))
    }

    func readUnfinished() throws -> Data? {
        try read(named: isUnfinishedBehind ? Self.behindName : Self.unfinishedName)
    }

    func writeUnfinished(_ data: Data) throws {
        try write(data, named: Self.unfinishedName, options: [.atomic, .completeFileProtection])

        // Of the two the other one counts from now on, should this one stay.
        try? FileManager.default.removeItem(at: folder.appending(path: Self.behindName))
    }

    var isUnfinishedBehind: Bool {
        !has(Self.unfinishedName) && has(Self.behindName)
    }

    func markUnfinishedBehind() throws {
        guard has(Self.unfinishedName) else {
            return
        }

        try? FileManager.default.removeItem(at: folder.appending(path: Self.behindName))
        try FileManager.default.moveItem(at: folder.appending(path: Self.unfinishedName), to: folder.appending(path: Self.behindName))
    }

    private func has(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: name).path)
    }

    func setUnfinishedAside() throws {
        let places = [messageFiles.folder] + [Self.unfinishedName, Self.behindName].map { folder.appending(path: $0) }
        let suffix = freeSuffix(beside: places)

        for place in places where FileManager.default.fileExists(atPath: place.path) {
            try FileManager.default.moveItem(at: place, to: place.appendingPathExtension(suffix))
        }
    }
}
