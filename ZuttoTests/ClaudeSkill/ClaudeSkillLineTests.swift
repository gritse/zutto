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

    /// Every single quote is written escaped, also one with a combining mark after
    /// it, which is another character to Swift and the same quote to a shell.
    @Test func quoteWithACombiningMarkAfterItIsEscaped() {
        #expect(ClaudeSkillLine.quoted("it'\u{301}s").unicodeScalars.elementsEqual("'it'\\''\u{301}s'".unicodeScalars))
        #expect(ClaudeSkillLine.quoted("'\u{200D}").unicodeScalars.elementsEqual("''\\''\u{200D}'".unicodeScalars))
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
