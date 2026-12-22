//
//  SystemChoices.swift
//  Zutto
//

import AppKit

/// The fonts and sounds the Mac has, by their names.
struct SystemChoices {
    var fontFamilies: () -> [String]
    var soundNames: () -> [String]

    /// The Mac's own. A sound is known by its file's name, as `NSSound(named:)` finds it.
    static let live = SystemChoices {
        NSFontManager.shared.availableFontFamilies
    } soundNames: {
        let folders = FileManager.default.urls(for: .libraryDirectory, in: .allDomainsMask).map { $0.appending(path: "Sounds") }
        let files = folders.flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }

        return Set(files.map { $0.deletingPathExtension().lastPathComponent })
            .filter { !$0.isEmpty && !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
