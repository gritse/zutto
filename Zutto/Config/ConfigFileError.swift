//
//  ConfigFileError.swift
//  Zutto
//

import Foundation

/// What can go wrong when Zutto writes its config file or opens it for editing.
nonisolated enum ConfigFileError: Error, Equatable {
    /// The config is a symbolic link to a file that is not there. Zutto writes nothing
    /// in its place, so that the link stays.
    case danglingLink(path: String, target: String)

    /// The file is there and could not be read. Nothing is written over it.
    case unreadable(reason: String)

    /// The file or its folder could not be written.
    case unwritable(reason: String)

    /// No app on the Mac opens plain text.
    case noEditor

    /// The editor did not open the file.
    case notOpened(reason: String)

    /// The failure in words, for the person and the log.
    var message: String {
        switch self {
        case .danglingLink(let path, let target):
            String(localized: "\(path) is a link to \(target), which is not there. Create that file, or remove the link.")

        case .unreadable(let reason):
            String(localized: "The config could not be read: \(reason)")

        case .unwritable(let reason):
            String(localized: "The config could not be written: \(reason)")

        case .noEditor:
            String(localized: "No app on this Mac opens plain text. Choose one for text files in the Finder's Get Info.")

        case .notOpened(let reason):
            String(localized: "The config could not be opened: \(reason)")
        }
    }
}
