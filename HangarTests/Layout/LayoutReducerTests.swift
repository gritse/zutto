//
//  LayoutReducerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// Where the window is with its saved layout: when it is read, when a change is saved,
/// and what is handed to the window to do to its workspaces.
struct LayoutReducerTests {
    private let saved = SavedLayout(workspaces: [SavedWorkspace(id: 1, tabs: [SavedTab(number: 1)])], selection: 1)
    private let tabs = [tabID(1, 1), tabID(2, 1)]

    // MARK: Reading

    @Test func windowThatAppearsReadsTheSavedLayout() {
        var phase = LayoutPhase.idle

        let result = beginLayout(phase: &phase, keepingLayout: true)

        #expect(phase == .idle)
        #expect(result.effects == [.load])
        #expect(result.step == nil)
    }

    @Test func windowThatKeepsNoLayoutStartsEmptyAndReadsNothing() {
        var phase = LayoutPhase.idle

        let result = beginLayout(phase: &phase, keepingLayout: false)

        #expect(phase == .off)
        #expect(result.effects.isEmpty)
        #expect(result.step == .startEmpty)
    }

    @Test func windowThatAppearsAgainReadsNothing() {
        var phase = LayoutPhase.loaded

        let result = beginLayout(phase: &phase, keepingLayout: true)

        #expect(phase == .loaded)
        #expect(result.effects.isEmpty)
        #expect(result.step == nil)
    }

    @Test func layoutThatWasReadIsHandedOverToBeBroughtBack() {
        var phase = LayoutPhase.idle

        expect(.loaded(saved), on: &phase, step: .restore(saved), phase: .loaded)
    }

    @Test func nothingSavedIsHandedOverAsTheFirstLaunch() {
        var phase = LayoutPhase.idle

        expect(.loaded(nil), on: &phase, step: .restore(nil), phase: .loaded)
    }

    @Test func layoutThatCouldNotBeReadStartsEmptyAndKeepsSaving() {
        var phase = LayoutPhase.idle

        expect(.loadFailed(message: "damaged"), on: &phase, step: .startEmpty, phase: .failed(message: "damaged"))
        #expect(phase.isSaving)
    }

    @Test func layoutThatMustBeLeftAloneStartsEmptyAndSavesNothing() {
        var phase = LayoutPhase.idle

        expect(.leftAlone(message: "newer"), on: &phase, step: .startEmpty, phase: .suspended(message: "newer"))
        #expect(!phase.isSaving)
    }

    @Test(arguments: [LayoutAction.loaded(nil), .loadFailed(message: "late"), .leftAlone(message: "late")])
    func answerAboutReadingThatComesASecondTimeIsDropped(action: LayoutAction) {
        var phase = LayoutPhase.loaded

        expect(action, on: &phase)
    }

    // MARK: Saving

    @Test func saveThatIsDueAsksWhereEveryShellIs() {
        var phase = LayoutPhase.loaded

        expect(.saveDue, on: &phase, tabs: tabs, effects: [.checkDirectories(tabs)])
    }

    @Test(arguments: [LayoutPhase.idle, .off, .suspended(message: "newer"), .closing, .closed])
    func saveThatIsDueWhileNothingIsSavedAsksNothing(phase: LayoutPhase) {
        var phase = phase

        expect(.saveDue, on: &phase, tabs: tabs)
    }

    @Test(arguments: [LayoutPhase.loaded, .failed(message: "disk full")])
    func answerAboutTheShellsIsHandedOverToBeSaved(phase: LayoutPhase) {
        var phase = phase

        expect(.directoriesChecked([tabID(1, 1): "/tmp"]), on: &phase, step: .save(directories: [tabID(1, 1): "/tmp"]))
    }

    @Test(arguments: [LayoutPhase.idle, .off, .suspended(message: "newer"), .closed])
    func answerAboutTheShellsWhileNothingIsSavedIsDropped(phase: LayoutPhase) {
        var phase = phase

        expect(.directoriesChecked([tabID(1, 1): "/tmp"]), on: &phase)
    }

    @Test func saveThatFailsIsRememberedUntilOneWorks() {
        var phase = LayoutPhase.loaded

        expect(.saveFailed(message: "disk full"), on: &phase, phase: .failed(message: "disk full"))
        expect(.saved, on: &phase, phase: .loaded)
    }

    @Test func saveThatFailsOnceTheAppIsQuittingChangesNothing() {
        var phase = LayoutPhase.closed

        expect(.saveFailed(message: "disk full"), on: &phase)
        expect(.saved, on: &phase)
    }

    // MARK: Quitting

    @Test func quittingSavesAtOnceAndDropsTheSaveThatWasWaiting() {
        var phase = LayoutPhase.loaded

        let effects = endLayout(phase: &phase, tabs: tabs)

        #expect(phase == .closing)
        #expect(effects == [.cancelSave, .checkDirectories(tabs)])
    }

    @Test func lastSaveIsHandedOverAndNothingIsSavedAfterIt() {
        var phase = LayoutPhase.closing

        expect(.directoriesChecked([:]), on: &phase, step: .save(directories: [:]), phase: .closed)
        expect(.directoriesChecked([:]), on: &phase)
    }

    @Test(arguments: [LayoutPhase.idle, .off, .suspended(message: "newer")])
    func quittingWhileNothingIsSavedSavesNothing(phase: LayoutPhase) {
        var phase = phase

        let effects = endLayout(phase: &phase, tabs: tabs)

        #expect(phase == .closed)
        #expect(effects.isEmpty)
    }

    // MARK: The setting

    @Test func turningTheSettingOffStopsTheSavingAndOnStartsIt() {
        #expect(layoutPhase(.loaded, keepingLayout: false) == .off)
        #expect(layoutPhase(.failed(message: "disk full"), keepingLayout: false) == .off)
        #expect(layoutPhase(.off, keepingLayout: true) == .loaded)
    }

    @Test(arguments: [LayoutPhase.idle, .suspended(message: "newer"), .closing, .closed])
    func settingChangesNothingBeforeTheWindowAppearedOrOnceTheAppQuits(phase: LayoutPhase) {
        #expect(layoutPhase(phase, keepingLayout: true) == phase)
        #expect(layoutPhase(phase, keepingLayout: false) == phase)
    }
}
