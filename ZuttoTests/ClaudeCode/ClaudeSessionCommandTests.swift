//
//  ClaudeSessionCommandTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The command that brings a Claude Code session back. It is typed into a shell from
/// what a file holds, so these tests are also about what must never get there.
struct ClaudeSessionCommandTests {
    private static let id = "b7300cd9-e472-49ee-bd42-1f06a7111317"

    // MARK: Resuming

    @Test func sessionIsResumedByItsId() {
        #expect(ClaudeSession(id: Self.id).command(resuming: true) == "claude --resume \(Self.id)")
    }

    @Test func idIsWrittenTheWayClaudeCodeWritesIt() {
        let session = ClaudeSession(id: "B7300CD9-E472-49EE-BD42-1F06A7111317")

        #expect(session.command(resuming: true) == "claude --resume \(Self.id)")
    }

    @Test func sessionThatCannotBeResumedStartsClaudeCodeAnew() {
        #expect(ClaudeSession(id: Self.id).command(resuming: false) == "claude")
    }

    // MARK: Config folder

    @Test func configFolderIsSetInFrontOfTheCommand() {
        let session = ClaudeSession(id: Self.id, configFolder: "/Users/me/.claude-work")

        #expect(session.command(resuming: true) == "CLAUDE_CONFIG_DIR='/Users/me/.claude-work' claude --resume \(Self.id)")
        #expect(session.command(resuming: false) == "CLAUDE_CONFIG_DIR='/Users/me/.claude-work' claude")
    }

    /// Every single quote of the folder is written escaped, also one with a combining
    /// mark after it, which is another character to Swift and the same quote to a
    /// shell.
    @Test func quoteWithACombiningMarkAfterItIsEscaped() throws {
        let command = try #require(ClaudeSession(id: Self.id, configFolder: "/tmp/it'\u{301}s").command(resuming: false))

        #expect(command.unicodeScalars.elementsEqual("CLAUDE_CONFIG_DIR='/tmp/it'\\''\u{301}s' claude".unicodeScalars))
    }

    /// Inside single quotes a shell reads every character as it is.
    @Test(arguments: [
        ("/Users/me/My Claude", "'/Users/me/My Claude'"),
        ("/tmp/$(touch x)", "'/tmp/$(touch x)'"),
        ("/tmp/a;b&c|d", "'/tmp/a;b&c|d'"),
        ("/tmp/`id`", "'/tmp/`id`'"),
        ("/tmp/it's", #"'/tmp/it'\''s'"#),
        ("/tmp/' ; rm -rf ~ ; '", #"'/tmp/'\'' ; rm -rf ~ ; '\'''"#),
    ])
    func configFolderIsQuotedSoThatTheShellReadsItAsOnePath(folder: String, quoted: String) {
        let session = ClaudeSession(id: Self.id, configFolder: folder)

        #expect(session.command(resuming: false) == "CLAUDE_CONFIG_DIR=\(quoted) claude")
    }

    // MARK: What is not entered

    /// The id is typed into a shell, so nothing but an id may pass.
    @Test(arguments: [
        "",
        "latest",
        "b7300cd9-e472-49ee-bd42-1f06a7111317; rm -rf ~",
        "$(touch /tmp/x)",
        "b7300cd9-e472-49ee-bd42-1f06a7111317 --dangerously-skip-permissions",
    ])
    func sessionThatIsNotAnIdHasNoCommand(id: String) {
        #expect(ClaudeSession(id: id).command(resuming: true) == nil)
        #expect(ClaudeSession(id: id).command(resuming: false) == nil)
    }

    @Test(arguments: [
        "",
        "relative/folder",
        "~/.claude-work",
        "/tmp/line\nbreak",
        "/tmp/return\rhere",
        "/tmp/escape\u{1B}[2J",
        "/tmp/zero\u{0}byte",
    ])
    func configFolderThatIsNotAPlainAbsolutePathHasNoCommand(folder: String) {
        let session = ClaudeSession(id: Self.id, configFolder: folder)

        #expect(session.command(resuming: true) == nil)
        #expect(session.command(resuming: false) == nil)
    }
}
