//
//  ConfigThemes.swift
//  Zutto
//

import Foundation

/// The themes a `theme` setting can name: the files in the person's `themes` folder
/// beside the config, then the themes that come with Zutto. One of the person's wins
/// over a bundled one of the same name, as the loader has it (`FileConfigLoader`).
nonisolated struct ConfigThemes: Equatable, Sendable {
    /// The person's own themes folder.
    let own: URL

    /// The folder of the themes that come with Zutto, or `nil` without one.
    let bundled: URL?

    /// Every theme's name, the person's first, each list in alphabetical order, a
    /// name once.
    var names: [String] {
        let own = Self.files(in: own)
        let bundled = bundled.map(Self.files).map { $0.filter { !own.contains($0) } } ?? []

        return own + bundled
    }

    /// Whether a theme of this name is there. A name with a path in it is looked for
    /// in the person's folder only.
    func contains(_ name: String) -> Bool {
        guard !name.isEmpty else {
            return false
        }

        if Self.isFile(own.appending(path: name)) {
            return true
        }

        guard let bundled, !name.contains("/") else {
            return false
        }

        return Self.isFile(bundled.appending(path: name))
    }

    private static func files(in folder: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []

        return names
            .filter { !$0.hasPrefix(".") && isFile(folder.appending(path: $0)) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private static func isFile(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false

        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }
}
