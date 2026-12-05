//
//  ShellProcessesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

struct ShellProcessesTests {
    @Test func shellAtItsPromptHasTheForeground() {
        #expect(ShellProcesses(shell: 500, foreground: 500).isShellInForeground)
    }

    @Test func shellThatRunsAProgramDoesNotHaveTheForeground() {
        #expect(!ShellProcesses(shell: 500, foreground: 612).isShellInForeground)
    }

    @Test func noShellIsNotInTheForeground() {
        #expect(!ShellProcesses(shell: 0, foreground: 0).isShellInForeground)
    }

    /// The system answers with -1 for a terminal that is gone.
    @Test func shellWithoutATerminalIsNotInTheForeground() {
        #expect(!ShellProcesses(shell: getpid(), foreground: -1).isShellInForeground)
    }
}
