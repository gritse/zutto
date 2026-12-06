//
//  WorkspaceTabTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// What a tab derives from its own values.
struct WorkspaceTabTests {
    // MARK: attention

    @Test func tabWithoutAProgramThatReportsAsksForNothing() {
        #expect(WorkspaceTab(id: tabID(1)).attention == nil)
        #expect(WorkspaceTab(id: tabID(1), outcomeWasSeen: true).attention == nil)
    }

    @Test(arguments: [
        (ProgramActivity.blocked, Attention.needsInput),
        (.done, .finished),
        (.failed, .failed),
    ])
    func tabWhoseProgramStoppedAsksForAttention(activity: ProgramActivity, attention: Attention) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(activity))

        #expect(tab.attention == attention)
    }

    @Test(arguments: [ProgramActivity.idle, .working])
    func tabWhoseProgramGoesOnAsksForNothing(activity: ProgramActivity) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(activity))

        #expect(tab.attention == nil)
    }

    @Test(arguments: [ProgramActivity.done, .failed])
    func tabWhoseProgramEndedStopsAskingOnceItWasSeen(activity: ProgramActivity) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(activity), outcomeWasSeen: true)

        #expect(tab.attention == nil)
    }

    /// The program goes on waiting, whether or not the person looked at the tab.
    @Test func tabWhoseProgramNeedsInputGoesOnAskingAfterItWasSeen() {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(.blocked), outcomeWasSeen: true)

        #expect(tab.attention == .needsInput)
    }

    // MARK: signal

    @Test func tabWithoutAProgramThatReportsHasNoSignal() {
        let tab = WorkspaceTab(id: tabID(1))

        #expect(tab.signal == nil)
    }

    @Test(arguments: [
        (ProgramActivity.done, TabSignal.finished),
        (.failed, .failed),
        (.blocked, .needsInput),
    ])
    func tabThatAsksForAttentionShowsWhy(activity: ProgramActivity, expected: TabSignal) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(activity))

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

    /// Once the person has seen the tab, what the program finished or failed at is no
    /// news any more.
    @Test(arguments: [ProgramActivity.done, .failed])
    func tabWhoseProgramEndedShowsIdleOnceItWasSeen(activity: ProgramActivity) {
        let tab = WorkspaceTab(id: tabID(1), status: .claudeCode(activity), outcomeWasSeen: true)

        #expect(tab.signal == .idle)
    }

    @Test func tabOfAProgramThatIsNotClaudeCodeHasASignalToo() {
        let tab = WorkspaceTab(id: tabID(1), status: ProgramStatus(program: "codex", activity: .working))

        #expect(tab.signal == .working)
    }

    // MARK: Moving

    @Test func movedTabIsTheSameTabUnderANewID() {
        var tab = WorkspaceTab(id: tabID(1, 3), name: "Deploy", directory: "/tmp", status: .claudeCode(.done))

        tab.outcomeWasSeen = true

        let moved = tab.moved(to: tabID(2, 7))

        #expect(moved.id == tabID(2, 7))
        #expect(moved == tab.moved(to: tabID(2, 7)))
        #expect(moved.moved(to: tabID(1, 3)) == tab)
    }

    // MARK: Directory name

    @Test func directoryNameIsTheLastPartOfTheDirectory() {
        let tab = WorkspaceTab(id: tabID(1), directory: "/Users/me/MyProjects/hangar/Hangar/Tabs")

        #expect(tab.directoryName == "Tabs")
    }

    @Test func directoryNameOfTheHomeDirectoryIsATilde() {
        #expect(WorkspaceTab(id: tabID(1), directory: NSHomeDirectory()).directoryName == "~")
        #expect(WorkspaceTab(id: tabID(1)).directoryName == "~")
    }

    @Test func directoryNameOfTheRootIsASlash() {
        #expect(WorkspaceTab(id: tabID(1), directory: "/").directoryName == "/")
    }
}
