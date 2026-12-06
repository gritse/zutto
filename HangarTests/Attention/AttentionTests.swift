//
//  AttentionTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// When a tab asks for attention, and when it stops: its program asks, and having the tab
/// on screen answers.
struct AttentionTests {
    /// A window with two workspaces of two tabs each. Workspace 1 and its tab 1 are on
    /// screen; workspace 2 has its tab 1 selected, out of sight.
    private func window() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2], selected: 1, claudeCode: [1, 2])
        state.workspaces[1] = .sample(id: 2, tabs: [1, 2], selected: 1, claudeCode: [1, 2])

        return state
    }

    private func report(_ activity: ProgramActivity, from tab: WorkspaceTab.ID) -> WorkspacesAction {
        .tabs(.terminal(tab, .programStatusChanged(.claudeCode(activity))), in: tab.workspace)
    }

    /// What every report from Claude Code asks for, beside what these tests are about:
    /// which session it is in.
    private func findsSession(in tab: WorkspaceTab.ID) -> WorkspacesEffect {
        .tabs(.findClaudeSession(tab, known: nil))
    }

    // MARK: What a program asks for

    @Test(arguments: [
        (ProgramActivity.blocked, Attention.needsInput),
        (.done, .finished),
        (.failed, .failed),
    ])
    func programThatStopsAsksForAttention(activity: ProgramActivity, attention: Attention) {
        #expect(Attention(activity) == attention)
    }

    @Test(arguments: [ProgramActivity.idle, .working])
    func programThatGoesOnAsksForNothing(activity: ProgramActivity) {
        #expect(Attention(activity) == nil)
    }

    @Test func onlyNeedingInputOutlastsBeingSeen() {
        #expect(Attention.finished.endsWhenSeen)
        #expect(Attention.failed.endsWhenSeen)
        #expect(!Attention.needsInput.endsWhenSeen)
    }

    @Test func needingInputIsMoreUrgentThanAFailureAndThatThanBeingFinished() {
        #expect([Attention.needsInput, .finished, .failed].sorted() == [.finished, .failed, .needsInput])
    }

    // MARK: Tasks a program started

    @Test(arguments: [ProgramActivity.idle, .working, .done, .failed])
    func blockedTaskMakesTheProgramBlockedWhateverItDoesItself(activity: ProgramActivity) {
        let status = ProgramStatus(program: "claude-code", activity: activity, tasks: [.working, .blocked])

        #expect(status == .claudeCode(.blocked))
    }

    @Test(arguments: [ProgramActivity.idle, .working, .done, .failed, .blocked])
    func tasksThatGoOnLeaveTheProgramAsItIs(activity: ProgramActivity) {
        let status = ProgramStatus(program: "claude-code", activity: activity, tasks: [.working, .working])

        #expect(status == .claudeCode(activity))
    }

    @Test func programWithoutTasksIsAsItReports() {
        let status = ProgramStatus(program: "claude-code", activity: .done, tasks: [])

        #expect(status == .claudeCode(.done))
    }

    // MARK: Asking

    @Test func tabInTheBackgroundAsksForAttention() {
        var state = window()

        expect(
            report(.blocked, from: tabID(1, 2)),
            on: &state,
            effects: [findsSession(in: tabID(1, 2)), .playSound(.bundled("attention-needs-input"), for: tabID(1, 2))]
        ) {
            $0.workspaces[0].tabs[1].status = .claudeCode(.blocked)
        }

        #expect(state.workspaces[0].tabs[1].attention == .needsInput)
    }

    @Test(arguments: [ProgramActivity.done, .failed])
    func tabInFrontDoesNotAskWhenItsProgramStopsForGood(activity: ProgramActivity) {
        var state = window()

        expect(report(activity, from: tabID(1, 1)), on: &state, effects: [findsSession(in: tabID(1, 1))]) {
            $0.workspaces[0].tabs[0].status = .claudeCode(activity)
            $0.workspaces[0].tabs[0].outcomeWasSeen = true
        }

        #expect(state.workspaces[0].tabs[0].attention == nil)
    }

    @Test func tabInFrontAsksAndIsHeardWhenItsProgramNeedsInput() {
        var state = window()

        expect(
            report(.blocked, from: tabID(1, 1)),
            on: &state,
            effects: [findsSession(in: tabID(1, 1)), .playSound(.bundled("attention-needs-input"), for: tabID(1, 1))]
        ) {
            $0.workspaces[0].tabs[0].status = .claudeCode(.blocked)
        }

        #expect(state.workspaces[0].tabs[0].attention == .needsInput)
    }

    @Test func tabInFrontThatNeedsInputAsksInSilenceWhenTheSettingSaysSo() {
        var state = window()

        state.config = Config(values: ["attention-sound-in-focused-tab": ["false"]])

        expect(report(.blocked, from: tabID(1, 1)), on: &state, effects: [findsSession(in: tabID(1, 1))]) {
            $0.workspaces[0].tabs[0].status = .claudeCode(.blocked)
        }

        #expect(state.workspaces[0].tabs[0].attention == .needsInput)
    }

    @Test func settingForTheTabInFrontLeavesTheOtherTabsTheirSound() {
        var state = window()

        state.config = Config(values: ["attention-sound-in-focused-tab": ["false"]])

        expect(
            report(.blocked, from: tabID(1, 2)),
            on: &state,
            effects: [findsSession(in: tabID(1, 2)), .playSound(.bundled("attention-needs-input"), for: tabID(1, 2))]
        ) {
            $0.workspaces[0].tabs[1].status = .claudeCode(.blocked)
        }
    }

    @Test func tabInFrontOfAWindowThePersonLeftIsHeardWhateverTheSetting() {
        var state = window()

        state.config = Config(values: ["attention-sound-in-focused-tab": ["false"]])
        state.isWindowActive = false

        expect(
            report(.blocked, from: tabID(1, 1)),
            on: &state,
            effects: [findsSession(in: tabID(1, 1)), .playSound(.bundled("attention-needs-input"), for: tabID(1, 1))]
        ) {
            $0.workspaces[0].tabs[0].status = .claudeCode(.blocked)
        }
    }

    @Test func selectedTabOfAWorkspaceInTheBackgroundAsksForAttention() {
        var state = window()

        expect(
            report(.done, from: tabID(2, 1)),
            on: &state,
            effects: [findsSession(in: tabID(2, 1)), .playSound(.bundled("attention-finished"), for: tabID(2, 1))]
        ) {
            $0.workspaces[1].tabs[0].status = .claudeCode(.done)
        }

        #expect(state.workspaces[1].tabs[0].attention == .finished)
    }

    // MARK: A window the person is not working in

    @Test func tabOnScreenAsksForAttentionWhileThePersonIsElsewhere() {
        var state = window()

        state.isWindowActive = false

        expect(
            report(.done, from: tabID(1, 1)),
            on: &state,
            effects: [findsSession(in: tabID(1, 1)), .playSound(.bundled("attention-finished"), for: tabID(1, 1))]
        ) {
            $0.workspaces[0].tabs[0].status = .claudeCode(.done)
        }

        #expect(state.workspaces[0].tabs[0].attention == .finished)
    }

    @Test func comingBackToTheWindowTakesTheMarkOffTheTabOnScreen() {
        var state = window()

        state.isWindowActive = false
        workspacesReduce(state: &state, action: report(.done, from: tabID(1, 1)))
        workspacesReduce(state: &state, action: report(.done, from: tabID(1, 2)))

        expect(.windowActivityChanged(isActive: true), on: &state, effects: [.daemon(.check)]) {
            $0.isWindowActive = true
            $0.workspaces[0].tabs[0].outcomeWasSeen = true
        }

        #expect(state.workspaces[0].tabs.map(\.attention) == [nil, .finished])
    }

    @Test func leavingTheWindowChangesNoMark() {
        var state = window()

        workspacesReduce(state: &state, action: report(.done, from: tabID(1, 2)))

        expect(.windowActivityChanged(isActive: false), on: &state) {
            $0.isWindowActive = false
        }
    }

    // MARK: Sound

    @Test(arguments: [
        (ProgramActivity.blocked, AttentionSound.bundled("attention-needs-input")),
        (.done, .bundled("attention-finished")),
        (.failed, .named("Basso")),
    ])
    func everyReasonHasItsOwnSoundWithoutASetting(activity: ProgramActivity, sound: AttentionSound) {
        var state = window()

        expect(
            report(activity, from: tabID(1, 2)),
            on: &state,
            effects: [findsSession(in: tabID(1, 2)), .playSound(sound, for: tabID(1, 2))]
        ) {
            $0.workspaces[0].tabs[1].status = .claudeCode(activity)
        }
    }

    @Test(arguments: [Attention.finished, .failed, .needsInput])
    func soundThatComesWithTheAppIsInTheApp(attention: Attention) {
        guard case .bundled(let name) = attention.defaultSound else {
            return
        }

        let file = Bundle.main.url(forResource: name, withExtension: SystemSoundPlayer.bundledSoundExtension)

        #expect(file != nil)
    }

    @Test func settingTurnsTheSoundOff() {
        var state = window()

        state.config = Config(values: ["attention-sound": ["none"]])

        expect(report(.blocked, from: tabID(1, 2)), on: &state, effects: [findsSession(in: tabID(1, 2))]) {
            $0.workspaces[0].tabs[1].status = .claudeCode(.blocked)
        }
    }

    @Test func tabThatKeepsAskingForTheSameReasonIsHeardOnce() {
        var state = window()

        workspacesReduce(state: &state, action: report(.blocked, from: tabID(1, 2)))

        expect(report(.blocked, from: tabID(1, 2)), on: &state, effects: [findsSession(in: tabID(1, 2))])
    }

    @Test func tabThatAsksForAnotherReasonIsHeardAgain() {
        var state = window()

        workspacesReduce(state: &state, action: report(.blocked, from: tabID(1, 2)))

        expect(
            report(.done, from: tabID(1, 2)),
            on: &state,
            effects: [findsSession(in: tabID(1, 2)), .playSound(.bundled("attention-finished"), for: tabID(1, 2))]
        ) {
            $0.workspaces[0].tabs[1].status = .claudeCode(.done)
        }
    }

    @Test func tabThatStopsAskingMakesNoSound() {
        var state = window()

        workspacesReduce(state: &state, action: report(.blocked, from: tabID(1, 2)))

        expect(report(.working, from: tabID(1, 2)), on: &state, effects: [findsSession(in: tabID(1, 2))]) {
            $0.workspaces[0].tabs[1].status = .claudeCode(.working)
        }
    }

    // MARK: The sound settings

    @Test func oneSettingChoosesTheSoundForEveryReason() {
        let config = Config(values: ["attention-sound": ["Funk"]])

        #expect(config.attentionSound(for: .needsInput) == .named("Funk"))
        #expect(config.attentionSound(for: .finished) == .named("Funk"))
        #expect(config.attentionSound(for: .failed) == .named("Funk"))
    }

    @Test func settingForOneReasonWinsOverTheOneForAll() {
        let config = Config(values: ["attention-sound": ["none"], "attention-sound-needs-input": ["Hero"]])

        #expect(config.attentionSound(for: .needsInput) == .named("Hero"))
        #expect(config.attentionSound(for: .finished) == nil)
    }

    @Test func oneReasonCanBeSilentWhileTheOthersKeepTheirSounds() {
        let config = Config(values: ["attention-sound-finished": ["None"]])

        #expect(config.attentionSound(for: .finished) == nil)
        #expect(config.attentionSound(for: .needsInput) == .bundled("attention-needs-input"))
    }

    @Test func oneReasonCanKeepItsOwnSoundWhileTheOthersAreChanged() {
        let config = Config(values: ["attention-sound": ["Funk"], "attention-sound-finished": ["Default"]])

        #expect(config.attentionSound(for: .finished) == .bundled("attention-finished"))
        #expect(config.attentionSound(for: .needsInput) == .named("Funk"))
    }

    @Test(arguments: ["~/Sounds/done.aiff", "/System/Library/Sounds/Tink.aiff"])
    func valueWithASlashIsASoundFile(path: String) {
        let config = Config(values: ["attention-sound": [path]])

        #expect(config.attentionSound(for: .finished) == .file(path))
    }

    // MARK: Having the tab on screen

    @Test func selectingTheTabTakesItsMarkOff() {
        var state = window()

        workspacesReduce(state: &state, action: report(.done, from: tabID(1, 2)))

        expect(.tabs(.tab(tabID(1, 2), .select), in: 1), on: &state) {
            $0.workspaces[0].selectedTab = tabID(1, 2)
            $0.workspaces[0].tabs[1].outcomeWasSeen = true
        }

        #expect(state.workspaces[0].tabs[1].attention == nil)
    }

    @Test func selectingATabThatNeedsInputKeepsItsMark() {
        var state = window()

        workspacesReduce(state: &state, action: report(.blocked, from: tabID(1, 2)))

        expect(.tabs(.tab(tabID(1, 2), .select), in: 1), on: &state) {
            $0.workspaces[0].selectedTab = tabID(1, 2)
        }

        #expect(state.workspaces[0].tabs[1].attention == .needsInput)
    }

    @Test func tabThatNeededInputStopsAskingOnceItsProgramGoesOn() {
        var state = window()

        workspacesReduce(state: &state, action: report(.blocked, from: tabID(1, 1)))

        expect(report(.working, from: tabID(1, 1)), on: &state, effects: [findsSession(in: tabID(1, 1))]) {
            $0.workspaces[0].tabs[0].status = .claudeCode(.working)
        }
    }

    @Test func selectingTheWorkspaceTakesTheMarkOffItsSelectedTabOnly() {
        var state = window()

        workspacesReduce(state: &state, action: report(.done, from: tabID(2, 1)))
        workspacesReduce(state: &state, action: report(.blocked, from: tabID(2, 2)))

        expect(.selectWorkspace(2), on: &state) {
            $0.selection = 2
            $0.workspaces[1].tabs[0].outcomeWasSeen = true
        }

        #expect(state.workspaces[1].tabs.map(\.attention) == [nil, .needsInput])
    }

    @Test func closingTheTabOnScreenTakesTheMarkOffTheOneThatTakesItsPlace() {
        var state = window()

        workspacesReduce(state: &state, action: report(.failed, from: tabID(1, 2)))

        expect(.closing(.runningProcessesChecked(target: .tab(tabID(1, 1)), processNames: [])), on: &state, effects: [.tabs(.endSession(tabID(1, 1)))]) {
            $0.workspaces[0].tabs.removeFirst()
            $0.workspaces[0].selectedTab = tabID(1, 2)
            $0.workspaces[0].tabs[0].outcomeWasSeen = true
        }

        #expect(state.workspaces[0].tabs[0].attention == nil)
    }
}
