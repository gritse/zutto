//
//  ClaudeExecutableTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// Where `claude` is looked for. No file is touched: the test says which paths are programs.
struct ClaudeExecutableTests {
    private let home = NSHomeDirectory()

    @Test func claudeOnTheAppsSearchPathIsFoundFirst() {
        let path = ClaudeExecutable.path(environment: ["PATH": "/usr/bin:/opt/tools/bin"]) { candidate in
            ["/opt/tools/bin/claude", "/opt/homebrew/bin/claude"].contains(candidate)
        }

        #expect(path == "/opt/tools/bin/claude")
    }

    @Test func claudeInAUsualPlaceIsFoundWithoutASearchPath() {
        let installed = home + "/.local/bin/claude"

        #expect(ClaudeExecutable.path(environment: [:]) { $0 == installed } == installed)
        #expect(ClaudeExecutable.path(environment: ["PATH": "/usr/bin"]) { $0 == "/opt/homebrew/bin/claude" } == "/opt/homebrew/bin/claude")
    }

    @Test func claudeThatIsNowhereIsNotFound() {
        #expect(ClaudeExecutable.path(environment: ["PATH": "/usr/bin:/bin"]) { _ in false } == nil)
    }

    @Test func claudeRunsWithItsOwnFolderAndTheUsualOnesInFrontOfTheAppsSearchPath() {
        let path = ClaudeExecutable.searchPath(for: "/opt/homebrew/bin/claude", appPath: "/usr/bin:/bin")

        #expect(path == "/opt/homebrew/bin:\(home)/.local/bin:\(home)/.claude/local:/usr/local/bin:/usr/bin:/bin")
    }

    @Test func searchPathNamesNoFolderTwiceAndNeedsNoAppPath() {
        let path = ClaudeExecutable.searchPath(for: "/usr/local/bin/claude", appPath: nil)

        #expect(path == "/usr/local/bin:\(home)/.local/bin:\(home)/.claude/local:/opt/homebrew/bin")
    }
}
