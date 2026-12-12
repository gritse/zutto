//
//  ClaudeSkillReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The offer, the menu command and their answers, before any tab opens.
struct ClaudeSkillReducerTests {
    private static let tab = ClaudeSkillTab(folder: "/Users/me/.config/zutto", line: "claude 'hi'")

    private func reduce(
        _ phase: ClaudeSkillPhase,
        _ action: ClaudeSkillAction,
        otherOfferIsMade: Bool = false
    ) -> (ClaudeSkillPhase, [ClaudeSkillEffect], ClaudeSkillTab?) {
        var phase = phase
        let result = claudeSkillReduce(phase: &phase, action: action, otherOfferIsMade: otherOfferIsMade)

        return (phase, result.effects, result.tab)
    }

    @Test func dueOfferIsMadeAndRememberedAtOnce() {
        let (phase, effects, _) = reduce(.idle, .launchChecked(offerIsDue: true))

        #expect(phase == .offered)
        #expect(effects == [.rememberOffer])
    }

    @Test func offerThatIsNotDueIsNotMade() {
        let (phase, effects, _) = reduce(.idle, .launchChecked(offerIsDue: false))

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    /// Another offer of the launch has the skill's wait, not remembered, for a later one.
    @Test func offerWaitsWhileAnotherIsMade() {
        let (phase, effects, _) = reduce(.idle, .launchChecked(offerIsDue: true), otherOfferIsMade: true)

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    @Test func acceptedOfferInstallsTheSkill() {
        let (phase, effects, _) = reduce(.offered, .accepted)

        #expect(phase == .idle)
        #expect(effects == [.install])
    }

    @Test func declinedOfferWritesNothing() {
        let (phase, effects, _) = reduce(.offered, .declined)

        #expect(phase == .idle)
        #expect(effects.isEmpty)
    }

    @Test func installedSkillPreparesTheTab() {
        #expect(reduce(.idle, .installed).1 == [.prepareTab])
    }

    @Test func readyTabIsHandedBack() {
        let (phase, effects, tab) = reduce(.idle, .tabReady(Self.tab))

        #expect(phase == .idle)
        #expect(effects.isEmpty)
        #expect(tab == Self.tab)
    }

    @Test func menuCommandLooksFirst() {
        #expect(reduce(.idle, .requested).1 == [.check])
        #expect(reduce(.offered, .requested).1.isEmpty)
    }

    @Test func menuWithTheSkillOpensTheTabAtOnce() {
        let (phase, effects, _) = reduce(.idle, .checked(claudeIsFound: true, skillIsInstalled: true))

        #expect(phase == .idle)
        #expect(effects == [.prepareTab])
    }

    @Test func menuWithoutTheSkillOffersItFirst() {
        let (phase, effects, _) = reduce(.idle, .checked(claudeIsFound: true, skillIsInstalled: false))

        #expect(phase == .offered)
        #expect(effects.isEmpty)
    }

    @Test func claudeThatIsNotFoundIsSaid() {
        let (phase, effects, _) = reduce(.idle, .checked(claudeIsFound: false, skillIsInstalled: true))

        #expect(phase == .claudeMissing)
        #expect(effects.isEmpty)
    }

    @Test func tabOpensAnywayWithTheSkill() {
        let (phase, effects, _) = reduce(.claudeMissing, .openedAnyway)

        #expect(phase == .idle)
        #expect(effects == [.install])
        #expect(reduce(.claudeMissing, .missingDismissed).0 == .idle)
    }

    @Test func failureIsShownUntilItIsDismissed() {
        let (phase, _, _) = reduce(.idle, .failed(message: "the disk is full"))

        #expect(phase == .failed(message: "the disk is full"))
        #expect(reduce(phase, .failureDismissed).0 == .idle)
    }
}
