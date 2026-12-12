//
//  ConfigText.swift
//  Zutto
//

import Foundation

/// How a config file's bytes are read as text, by the loader and by `zutto config
/// check` alike: as UTF-8, a byte that is not one in its place read as U+FFFD, so that
/// bytes below the settings reference, which nothing reads, cannot make the whole file
/// unreadable; and without the byte order mark an editor may put first.
nonisolated enum ConfigText {
    static func decode(_ data: Data) -> String {
        let text = String(decoding: data, as: UTF8.self)

        return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    /// Whether a line has bytes that were not UTF-8.
    static func hasUnreadableBytes(_ line: some StringProtocol) -> Bool {
        line.unicodeScalars.contains("\u{FFFD}")
    }
}
