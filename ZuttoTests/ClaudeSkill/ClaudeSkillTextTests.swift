//
//  ClaudeSkillTextTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The skill's text: frontmatter Claude Code reads, the marker as the config has it,
/// and short.
struct ClaudeSkillTextTests {
    private let lines = ClaudeSkillText.text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

    @Test func frontmatterHasTheNameDescriptionAndTools() throws {
        #expect(lines.first == "---")

        let end = try #require(lines.dropFirst().firstIndex(of: "---"))
        let frontmatter = lines[1..<end]

        #expect(frontmatter.contains("name: \(ClaudeSkillText.name)"))
        #expect(frontmatter.contains("allowed-tools: Bash(zutto *)"))
        #expect(frontmatter.contains { $0.hasPrefix("description: Configure Zutto") })
        #expect(frontmatter.count == 3)
    }

    @Test func namesTheMarkerExactly() {
        #expect(lines.contains { $0.contains("`" + ConfigReference.marker + "`") })
    }

    @Test func staysShort() {
        #expect(lines.count < 60)
    }

    @Test func namesTheToolsFallbacks() {
        #expect(ClaudeSkillText.text.contains("\"$ZUTTO_BIN_DIR/zutto\""))
        #expect(ClaudeSkillText.text.contains("zutto config --help"))
        #expect(ClaudeSkillText.text.contains("zutto config check"))
        #expect(ClaudeSkillText.text.contains("zutto reload"))
    }
}
