//
//  ShellWordsInRealShellsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What Zutto writes as one word of a shell's line (`String.shellQuoted`,
/// `String.shellEscaped`, `ClaudeSkillLine.quoted`, the folder in
/// `ClaudeCodeProgram.command`), read by the Mac's own zsh and bash: each shell must
/// read the word back as the text it was made from, to the letter, whatever
/// combining marks stand in it.
struct ShellWordsInRealShellsTests {
    /// Texts with what a shell reads as more than itself, each also with a combining
    /// mark or a joiner after it, which makes it another character to Swift.
    private static let texts = [
        "plain", "two words", "it's", "a;b", "$HOME", "`x`", "a\\b", "*",
        "it'\u{301}s", "'\u{200D}", "a \u{301}b", "a;\u{301}b", "a$\u{301}b", "a`\u{301}b`", "a\\\u{301}b", "e\u{301}'\u{301}'",
    ]

    private static let shells = ["/bin/zsh", "/bin/bash"]

    /// What a shell prints when it is handed a line that prints these words, one a
    /// line: the words as it read them.
    private static func read(by shell: String, words: [String]) async throws -> [String] {
        let folder = try TemporaryFolder()
        let script = folder.url.appending(path: "script")
        let lines = words.map { "printf '%s\\n' " + $0 }

        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: script)

        let run = try await ToolRun.result(of: shell, arguments: [script.path], environment: ["HOME": folder.url.path])

        #expect(run.status == 0, "\(String(decoding: run.errors, as: UTF8.self))")
        #expect(run.errors.isEmpty, "\(String(decoding: run.errors, as: UTF8.self))")

        return String(decoding: run.output, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
    }

    /// Compared by Unicode scalars: two texts that differ in them can be the same
    /// characters to Swift.
    private static func expect(_ read: [String], toBe texts: [String]) {
        #expect(read.map { Array($0.unicodeScalars) } == texts.map { Array($0.unicodeScalars) })
    }

    @Test(arguments: shells)
    func quotedWordIsReadAsTheText(shell: String) async throws {
        Self.expect(try await Self.read(by: shell, words: Self.texts.map(\.shellQuoted)), toBe: Self.texts)
        Self.expect(try await Self.read(by: shell, words: Self.texts.map(ClaudeSkillLine.quoted)), toBe: Self.texts)
    }

    @Test(arguments: shells)
    func escapedWordIsReadAsTheText(shell: String) async throws {
        Self.expect(try await Self.read(by: shell, words: Self.texts.map(\.shellEscaped)), toBe: Self.texts)
    }

    /// The folder Claude Code is told, in the line that brings a session back: the
    /// shell hands the program the folder as it is.
    @Test(arguments: shells)
    func claudeCodesFolderIsReadAsTheFolder(shell: String) async throws {
        // A folder with a joiner in it is one Claude Code's line is not made for.
        let folders = Self.texts.filter { !$0.unicodeScalars.contains("\u{200D}") }.map { "/tmp/" + $0 }
        let id = "b7300cd9-e472-49ee-bd42-1f06a7111317"

        let words = try folders.map { folder in
            // The assignment in front of `claude`, as a word of its own.
            let command = try #require(ClaudeCodeProgram.command(id: id, configFolder: folder, resuming: false))

            return String(try #require(command.dropLast(" claude".count).split(separator: "=", maxSplits: 1).last))
        }

        Self.expect(try await Self.read(by: shell, words: words), toBe: folders)
    }
}
