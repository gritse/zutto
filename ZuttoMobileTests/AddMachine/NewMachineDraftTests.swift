//
//  NewMachineDraftTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What the form for a new machine makes of what was typed.
@MainActor
struct NewMachineDraftTests {
    @Test func machineNobodyNamedIsCalledWhatItsHostIs() {
        #expect(MachineDraft.sample.named.name == "studio.local")
    }

    @Test func nameOfBlanksIsNone() {
        var draft = MachineDraft.sample
        draft.name = "  "

        #expect(draft.named.name == "studio.local")
    }

    @Test func nameThatWasTypedStays() {
        var draft = MachineDraft.sample
        draft.name = "Studio"

        #expect(draft.named == draft)
    }

    @Test func hostAndUserAreEnoughToAddAMachine() {
        let store = ZuttoStore.preview(.firstLaunch)

        #expect(store.problems(in: MachineDraft.sample.named).isEmpty)
        #expect(store.add(MachineDraft.sample.named) != nil)
    }

    /// Behind the sheet the welcome stays until the machine is saved.
    @Test func machineThatIsOnlyTriedDoesNotEndTheWelcome() throws {
        let store = ZuttoStore.preview(.firstLaunch)
        let id = try #require(store.add(MachineDraft.sample.named))

        #expect(store.showsWelcome)

        store.save(id)

        #expect(!store.showsWelcome)
    }

    @Test func emptyFormHasNothingToLose() {
        #expect(!MachineDraft.newMachine.hasTypedText)
        #expect(MachineDraft.sample.hasTypedText)
    }
}
