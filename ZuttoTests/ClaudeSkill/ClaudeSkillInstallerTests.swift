//
//  ClaudeSkillInstallerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// Writing the skill for Claude Code into a home folder of the test's, and keeping it
/// up to date without writing over an edit.
@MainActor
final class ClaudeSkillInstallerTests {
    private let folder: TemporaryFolder
    private let suite: String
    private let defaults: UserDefaults

    init() throws {
        folder = try TemporaryFolder()
        suite = "ZuttoTests-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private var file: URL { folder.url.appending(path: ".claude/skills/zutto/SKILL.md") }

    private func installer(text: String = "one\n", environment: [String: String] = [:]) -> ClaudeSkillInstaller {
        ClaudeSkillInstaller(environment: environment, home: folder.url, defaults: defaults, text: text)
    }

    private func written() throws -> String {
        try String(contentsOf: file, encoding: .utf8)
    }

    @Test func freshInstallWritesTheSkill() throws {
        let installer = installer()

        #expect(!installer.isInstalled)

        try installer.install()

        #expect(installer.isInstalled)
        #expect(try written() == "one\n")
        #expect(installer.configFolder == nil)
        #expect(installer.skillFolder == "~/.claude/skills/zutto")
    }

    @Test func unEditedSkillIsUpdatedAtLaunch() throws {
        try installer(text: "one\n").install()

        installer(text: "two\n").updateIfUnedited()

        #expect(try written() == "two\n")
    }

    @Test func editedSkillIsNeverWrittenOver() throws {
        try installer(text: "one\n").install()
        try "mine\n".write(to: file, atomically: true, encoding: .utf8)

        installer(text: "two\n").updateIfUnedited()
        try installer(text: "two\n").install()

        #expect(try written() == "mine\n")
    }

    @Test func deletedSkillStaysGoneAtLaunchAndComesBackWhenAsked() throws {
        try installer(text: "one\n").install()
        try FileManager.default.removeItem(at: file)

        installer(text: "two\n").updateIfUnedited()

        #expect(!FileManager.default.fileExists(atPath: file.path))

        try installer(text: "two\n").install()

        #expect(try written() == "two\n")
    }

    @Test func skillGoesWhereClaudeCodeIsToldToKeepItsFiles() throws {
        let config = folder.url.appending(path: "claude-config").path
        let installer = installer(environment: ["CLAUDE_CONFIG_DIR": config])

        try installer.install()

        #expect(installer.configFolder == config)
        #expect(installer.skillFolder == "~/claude-config/skills/zutto")
        #expect(FileManager.default.fileExists(atPath: config + "/skills/zutto/SKILL.md"))
    }

    @Test func offerIsRemembered() {
        #expect(!installer().wasOffered)

        installer().rememberOffer()

        #expect(installer().wasOffered)
    }
}
