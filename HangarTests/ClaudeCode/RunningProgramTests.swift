//
//  RunningProgramTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// Which programs Hangar takes for Claude Code's own executable, and so may run.
struct RunningProgramTests {
    @Test(arguments: [
        "/Users/me/.local/share/claude/versions/2.1.330",
        "/Users/me/.local/bin/claude",
        "/opt/homebrew/bin/claude",
    ])
    func executableNamedClaudeOrKeptInAFolderOfThatNameIsClaudeCode(executable: String) {
        #expect(RunningProgram(pid: 1, executable: executable).isClaudeCodeExecutable)
    }

    @Test(arguments: [
        "/usr/bin/ssh",
        "/opt/homebrew/bin/node",
        "/bin/zsh",
        "/Users/me/bin/claude-wrapper",
        "/Applications/Claude.app/Contents/MacOS/Claude",
        // A folder named `claude` further up, such as a home folder, says nothing.
        "/Users/claude/.nvm/versions/node/v22/bin/node",
        "/Users/me/src/claude/tools/lint",
        "/Users/me/.local/share/claude/versions/2.1.330/helper",
        "/Users/me/.local/share/claude/2.1.330",
    ])
    func otherExecutableIsNotClaudeCode(executable: String) {
        #expect(!RunningProgram(pid: 1, executable: executable).isClaudeCodeExecutable)
    }

    // MARK: Config folder

    @Test func configFolderIsTheOneClaudeCodeWasStartedWith() {
        let program = RunningProgram(pid: 1, executable: "claude", environment: ["CLAUDE_CONFIG_DIR": "/Users/me/.claude-work"])

        #expect(program.claudeConfigFolder == "/Users/me/.claude-work")
    }

    @Test func claudeCodeThatWasToldNothingHasNoConfigFolder() {
        let program = RunningProgram(pid: 1, executable: "claude", environment: ["HOME": "/Users/me"])

        #expect(program.claudeConfigFolder == nil)
    }

    /// Claude Code takes an absolute path only, and works the folder out by itself for
    /// anything else.
    @Test(arguments: ["", "relative/folder", "~/.claude-work"])
    func folderThatIsNotAnAbsolutePathIsNoConfigFolder(folder: String) {
        let program = RunningProgram(pid: 1, executable: "claude", environment: ["CLAUDE_CONFIG_DIR": folder])

        #expect(program.claudeConfigFolder == nil)
    }
}
