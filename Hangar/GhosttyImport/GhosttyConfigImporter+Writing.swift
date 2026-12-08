//
//  GhosttyConfigImporter+Writing.swift
//  Hangar
//

import Foundation
import os

// What a copy writes into Hangar's config, and says in the log. Only a config that sets
// nothing is written over, and the person's own lines in it stay.

extension GhosttyConfigImporter {
    /// Whether Hangar has a config that sets something above its settings reference. A
    /// config of comments alone, as the default one Hangar writes, is no config of the
    /// person's settings: a copy goes into it.
    var hasOwnSettings: Bool {
        guard let text = try? String(contentsOf: hangar.config, encoding: .utf8) else {
            return FileManager.default.fileExists(atPath: hangar.config.path)
        }

        return ConfigReference.linesAbove(in: text).contains { ConfigLine($0) != nil }
    }

    /// The config a copy writes: the lines of the config there above its reference, but
    /// for the default one's header, then the copied lines, then the reference.
    static func config(with lines: [String], below existing: String?) -> String {
        let above = existing.map(ConfigReference.linesAbove) ?? []
        var kept = DefaultConfig.isHeader(above) ? [] : above.map(String.init)

        while let last = kept.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            kept.removeLast()
        }

        let body = kept.isEmpty ? lines : kept + [""] + lines

        return ConfigReference.replacingSection(in: body.joined(separator: "\n"))
    }

    /// Names in the log, in full, what the copy left out.
    static func log(_ summary: GhosttyImportSummary) {
        for key in summary.unknownKeys {
            logger.notice("Left out a Ghostty setting Hangar does not have: \(key, privacy: .public)")
        }

        for line in summary.unusableValues + summary.unreadableLines {
            logger.notice("Left out a Ghostty line Hangar cannot use: \(line, privacy: .public)")
        }

        if summary.filesNotRead > 0 {
            logger.notice("Did not read \(summary.filesNotRead) Ghostty config files: \(GhosttyConfigFiles.maxFiles) are read at most")
        }
    }
}
