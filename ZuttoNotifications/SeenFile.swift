//
//  SeenFile.swift
//  ZuttoNotifications
//

import Foundation
import ZuttoPush

/// The messages this phone had lately (`PushSeen`), in this extension's own folder: the app
/// has no use for them. It can be read while the phone is locked, once it was unlocked since
/// it started, and is in no backup. What fails here costs a sound at most, so it is told to
/// nobody.
///
/// Two messages at the same moment may both read it before either writes, and one name is lost
/// then: if that message is sent again, it rings once more.
enum SeenFile {
    private static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Zutto", directoryHint: .isDirectory)
    }

    private static var file: URL {
        folder.appending(path: "seen.json")
    }

    static func read() -> PushSeen {
        PushSeen(reading: try? Data(contentsOf: file))
    }

    static func write(_ seen: PushSeen) {
        var folder = folder
        var values = URLResourceValues()

        values.isExcludedFromBackup = true

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? folder.setResourceValues(values)
        try? seen.bytes?.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
