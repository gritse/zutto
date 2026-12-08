//
//  GhosttyImportReducerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct GhosttyImportReducerTests {
    /// Applies one action to a phase and returns the phase after it with the effects.
    private func reduce(_ phase: GhosttyImportPhase, _ action: GhosttyImportAction) -> (GhosttyImportPhase, [GhosttyImportEffect]) {
        var phase = phase
        let effects = ghosttyImportReduce(phase: &phase, action: action).effects

        return (phase, effects)
    }

    @Test func onlyTheAnswerThatTheSettingsWereCopiedSaysSo() {
        var phase = GhosttyImportPhase.idle

        #expect(ghosttyImportReduce(phase: &phase, action: .copied(.sample)).didCopy)
        #expect(!ghosttyImportReduce(phase: &phase, action: .checked(isAvailable: true)).didCopy)
        #expect(!ghosttyImportReduce(phase: &phase, action: .accepted).didCopy)
        #expect(!ghosttyImportReduce(phase: &phase, action: .failed(message: "no")).didCopy)
    }

    @Test func settingsToCopyAreOfferedAndTheOfferIsRememberedAtOnce() {
        let (phase, effects) = reduce(.idle, .checked(isAvailable: true))

        #expect(phase == .offered)
        #expect(effects == [.rememberOffer])
    }

    @Test func nothingToCopyOffersNothing() {
        let (phase, effects) = reduce(.idle, .checked(isAvailable: false))

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    @Test func acceptingCopiesTheSettings() {
        let (phase, effects) = reduce(.offered, .accepted)

        #expect(phase == .idle)
        #expect(effects == [.copy])
    }

    @Test func decliningCopiesNothing() {
        let (phase, effects) = reduce(.offered, .declined)

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    @Test(arguments: [GhosttyImportAction.accepted, .declined])
    func answerWithoutAQuestionDoesNothing(action: GhosttyImportAction) {
        let (phase, effects) = reduce(.idle, action)

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    @Test func failedCopyIsKeptWithItsReason() {
        let (phase, effects) = reduce(.idle, .failed(message: "disk full"))

        #expect(phase == .failed(message: "disk full"))
        #expect(effects.isEmpty)
    }

    @Test func dismissingTheFailurePutsItAway() {
        let (phase, effects) = reduce(.failed(message: "disk full"), .failureDismissed)

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    @Test func windowReadsTheConfigAgainOnceTheSettingsAreCopied() {
        var state = WorkspacesState()

        state.isDark = true

        expect(.ghosttyImport(.copied(.sample)), on: &state, effects: [.config(.load(isDark: true))]) {
            $0.ghosttyImport = .copied(.sample)
        }
    }

    @Test func copiedSettingsAreSummedUpUntilTheSummaryIsDismissed() {
        let (copied, copiedEffects) = reduce(.idle, .copied(.sample))
        let (dismissed, dismissedEffects) = reduce(copied, .summaryDismissed)

        #expect(copied == .copied(.sample))
        #expect(copiedEffects.isEmpty)
        #expect(dismissed == .idle)
        #expect(dismissedEffects.isEmpty)
    }

    @Test func summaryDismissedWithoutASummaryDoesNothing() {
        let (phase, effects) = reduce(.offered, .summaryDismissed)

        #expect(phase == .offered)
        #expect(effects.isEmpty)
    }

    @Test func windowAsksOnlyOnceItAppearsWhetherThereIsAnythingToOffer() {
        var state = WorkspacesState()

        state.layoutPhase = .loaded

        expect(.windowAppeared, on: &state)
    }
}
