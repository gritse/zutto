//
//  ClaudeSkillInstaller.swift
//  Zutto
//

import CryptoKit
import Foundation

/// Writes the skill into Claude Code's folder: `$CLAUDE_CONFIG_DIR/skills/zutto/` when
/// the app's environment names one, else `~/.claude/skills/zutto/`, and remembers the
/// SHA-256 of what it wrote in the defaults, so that a file the person edited is never
/// written over.
final class ClaudeSkillInstaller: ClaudeSkillInstalling {
    static let writtenKey = "claudeSkillWritten"
    static let offeredKey = "claudeSkillWasOffered"

    let configFolder: String?
    let skillFolder: String
    private let environment: [String: String]
    private let file: URL
    private let defaults: UserDefaults
    private let text: String

    /// - Parameters:
    ///   - environment: The app's environment, for `CLAUDE_CONFIG_DIR`.
    ///   - home: The person's home folder.
    ///   - text: What the skill says; a test hands in another version.
    init(environment: [String: String], home: URL, defaults: UserDefaults, text: String = ClaudeSkillText.text) {
        let named = environment[ClaudeSession.configFolderVariable].flatMap { $0.hasPrefix("/") ? $0 : nil }
        let folder = named.map { URL(filePath: $0, directoryHint: .isDirectory) } ?? home.appending(path: ".claude")

        configFolder = named
        self.environment = environment
        file = folder.appending(path: "skills/\(ClaudeSkillText.name)/SKILL.md")
        skillFolder = Self.abbreviated(file.deletingLastPathComponent().path, home: home.path)
        self.defaults = defaults
        self.text = text
    }

    var isInstalled: Bool {
        FileManager.default.fileExists(atPath: file.path)
    }

    var claudeIsFound: Bool {
        ClaudeExecutable.path(environment: environment) != nil
    }

    var wasOffered: Bool {
        defaults.bool(forKey: Self.offeredKey)
    }

    func rememberOffer() {
        defaults.set(true, forKey: Self.offeredKey)
    }

    func updateIfUnedited() {
        guard isUnedited, Self.hash(of: Data(text.utf8)) != defaults.string(forKey: Self.writtenKey) else {
            return
        }

        try? write()
    }

    func install() throws(ClaudeSkillError) {
        guard !isInstalled || isUnedited else {
            return
        }

        try write()
    }

    /// Whether the file is there and is what Zutto wrote last.
    private var isUnedited: Bool {
        guard let data = FileManager.default.contents(atPath: file.path), let written = defaults.string(forKey: Self.writtenKey) else {
            return false
        }

        return Self.hash(of: data) == written
    }

    private func write() throws(ClaudeSkillError) {
        let data = Data(text.utf8)

        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            throw .notWritten(path: file.path, reason: error.localizedDescription)
        }

        defaults.set(Self.hash(of: data), forKey: Self.writtenKey)
    }

    /// The path with `~` for the home folder at its start.
    private static func abbreviated(_ path: String, home: String) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    private static func hash(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
