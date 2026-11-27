//
//  WorkspaceTabTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What a tab derives from its own values.
struct WorkspaceTabTests {
    // MARK: signal

    @Test func tabWithoutAProgramThatReportsHasNoSignal() {
        let tab = WorkspaceTab(id: tabID(1))

        #expect(tab.signal == nil)
    }

    @Test(arguments: [
        (Attention.finished, TabSignal.finished),
        (.failed, .failed),
        (.needsInput, .needsInput),
    ])
    func tabThatAsksForAttentionShowsWhy(attention: Attention, expected: TabSignal) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(), attention: attention)

        #expect(tab.signal == expected)
    }

    @Test func tabWhoseProgramIsAtWorkShowsWorking() {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(.working))

        #expect(tab.signal == .working)
    }

    @Test func tabWhoseProgramWaitsForThePersonShowsIdle() {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(.idle))

        #expect(tab.signal == .idle)
    }

    /// Without the attention, which seeing the tab took off, what the program finished
    /// or failed at is no news any more.
    @Test(arguments: [ProgramActivity.done, .failed])
    func tabWhoseProgramEndedShowsIdleOnceItWasSeen(activity: ProgramActivity) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(activity))

        #expect(tab.signal == .idle)
    }

    @Test func tabOfAProgramThatIsNotClaudeCodeHasASignalToo() {
        let tab = WorkspaceTab(id: tabID(1), status: ProgramStatus(program: "codex", activity: .working))

        #expect(tab.signal == .working)
    }
}
