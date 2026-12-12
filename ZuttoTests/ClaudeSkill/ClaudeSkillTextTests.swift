//
//  ClaudeSkillTextTests.swift
//  ZuttoTests
//

import Foundation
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
        #expect(frontmatter.contains { $0.hasPrefix("description: \"Configure Zutto") })
        #expect(frontmatter.count == 3)
    }

    /// Claude Code drops a frontmatter that is not YAML, and with it the description
    /// and the tools: a plain value with `: ` or ` #` in it is no YAML.
    @Test func frontmatterValuesAreYAML() throws {
        let end = try #require(lines.dropFirst().firstIndex(of: "---"))

        for line in lines[1..<end] {
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            let value = try #require(parts.last)

            #expect(parts.count == 2, "\(line)")

            if value.hasPrefix("\"") {
                #expect(value.hasSuffix("\"") && !value.dropFirst().dropLast().contains("\""), "\(line)")
            } else {
                #expect(!value.contains(": ") && !value.contains(" #") && !value.hasSuffix(":"), "\(line)")
            }
        }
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
