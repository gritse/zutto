//
//  ClaudeSkillLineTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The line that starts Claude Code in the tab, quoted for the shell.
struct ClaudeSkillLineTests {
    @Test func plainLineIsClaudeWithThePrompt() {
        #expect(ClaudeSkillLine.make(zuttoHome: nil, claudeConfigFolder: nil) == "claude '" + ClaudeSkillLine.prompt + "'")
    }

    @Test func zuttoHomeAndClaudesFolderGoInFrontQuoted() {
        let line = ClaudeSkillLine.make(zuttoHome: "/tmp/z z", claudeConfigFolder: "/Users/me/it's")

        #expect(line.hasPrefix("ZUTTO_HOME='/tmp/z z' CLAUDE_CONFIG_DIR='/Users/me/it'\\''s' claude '"))
    }

    /// A folder with a control character would type more than the line: it is left out.
    @Test func folderThatCannotBeTypedIsLeftOut() {
        let line = ClaudeSkillLine.make(zuttoHome: "/tmp/a\nrm -rf ~", claudeConfigFolder: "/tmp/b\u{1B}[31m")

        #expect(line == ClaudeSkillLine.make(zuttoHome: nil, claudeConfigFolder: nil))
    }

    @Test func promptWorksWithoutTheSkill() {
        #expect(ClaudeSkillLine.prompt.contains("zutto --help"))
        #expect(!ClaudeSkillLine.prompt.contains("'"))
    }
}
