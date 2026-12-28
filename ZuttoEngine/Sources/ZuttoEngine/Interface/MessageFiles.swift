//
//  MessageFiles.swift
//  ZuttoEngine
//

public import Foundation

/// The files of the messages the person writes, on this phone: one folder, in which each is named by its id. They are
/// locked with the phone and in no backup, and each goes with its message.
public nonisolated struct MessageFiles: Sendable {
    let folder: URL

    /// Where the made-up stores have theirs, each in a folder of its own: all of them in one place, to be found again
    /// by a run that did not make them.
    static let madeUp = FileManager.default.temporaryDirectory.appending(path: "Zutto Demo", directoryHint: .isDirectory)

    /// Removes every file, with the folder: for a demo that is left.
    public func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Writes a file for a message that is being written.
    ///
    /// - Parameter name: What it is called (`MessageAttachment.name`).
    public func keep(_ data: Data, id: UUID, name: String) throws -> MessageAttachment {
        let attachment = attachment(id, name: name)

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var folder = folder
        var values = URLResourceValues()

        values.isExcludedFromBackup = true

        try folder.setResourceValues(values)
        try data.write(to: attachment.file, options: [.atomic, .completeFileProtection])

        return attachment
    }

    /// Removes a file that went into no message. One that did goes with that.
    public func remove(_ attachment: MessageAttachment) {
        try? FileManager.default.removeItem(at: attachment.file)
    }

    /// The file of this id.
    func attachment(_ id: UUID, name: String) -> MessageAttachment {
        MessageAttachment(id: id, file: folder.appending(path: id.uuidString), name: name)
    }

    func has(_ attachment: MessageAttachment) -> Bool {
        FileManager.default.fileExists(atPath: attachment.file.path)
    }

    /// Removes every file but these.
    func tidy(keeping kept: Set<UUID>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []

        for name in names where !kept.contains(where: { $0.uuidString == name }) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
