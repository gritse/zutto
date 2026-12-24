//
//  MachineDraftTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// The fields of a machine's sheet: what is wrong with them, and what they change.
struct MachineDraftTests {
    private static let machines = [RemoteMachine.sample(name: "a", destination: "host"), .sampleMac(name: "b")]

    private func draft(of original: RemoteMachine? = nil, _ change: (inout MachineDraft) -> Void = { _ in }) -> MachineDraft {
        var draft = MachineDraft(of: original, among: Self.machines)

        change(&draft)

        return draft
    }

    @Test func emptyFieldsAreIncompleteAndNoProblem() {
        let draft = draft()

        #expect(draft.nameProblem == nil)
        #expect(draft.destinationProblem == nil)
        #expect(!draft.isComplete)
        #expect(draft.edit == nil)
    }

    @Test(arguments: [
        (" ", "at least one visible character"),
        ("\u{200B}", "at least one visible character"),
        ("x\ny", "line break"),
        ("a", "Another machine is called “a”"),
        (" b ", "Another machine is called “b”"),
    ])
    func nameThatCannotBeIsSaid(name: String, problem: String) {
        let draft = draft { $0.name = name; $0.destination = "there" }

        #expect(draft.nameProblem?.contains(problem) == true)
        #expect(!draft.isComplete)
        #expect(draft.edit == nil)
    }

    @Test(arguments: [("-oX", "can’t start with “-”"), (" a b ", "can’t contain spaces"), (" a\tb", "blanks or control characters")])
    func destinationThatCannotBeIsSaid(destination: String, problem: String) {
        let draft = draft { $0.name = "c"; $0.destination = destination }

        #expect(draft.destinationProblem?.contains(problem) == true)
        #expect(!draft.isComplete)
        #expect(draft.edit == nil)
    }

    @Test func whatALinuxMachineNeedsLinksTheReleases() throws {
        let needs = draft().needs
        let range = try #require(needs.range(of: "releases page"))

        #expect(needs[range].link?.absoluteString == ReleasePage.ofThisApp.url)
        #expect(String(needs.characters).hasSuffix("from the releases page."))
        #expect(draft { $0.kind = .mac }.needs.runs.allSatisfy { $0.link == nil })
    }

    @Test func newMachineIsAddedInUse() {
        let draft = draft { $0.name = " c "; $0.destination = " me@there "; $0.kind = .mac }

        #expect(draft.isComplete)
        #expect(!draft.renames)
        #expect(draft.edit == .add(.sampleMac(name: "c", destination: "me@there")))
    }

    @Test func savingNamesOnlyWhatIsDifferent() throws {
        let original = Self.machines[0]

        #expect(draft(of: original).isComplete)
        #expect(draft(of: original).edit == nil)
        #expect(draft(of: original) { $0.name = " a " }.edit == nil)
        #expect(draft(of: original) { $0.name = "c" }.edit == .change("a", MachineChange(name: "c")))
        #expect(draft(of: original) { $0.kind = .mac }.edit == .change("a", MachineChange(kind: .mac)))
        #expect(draft(of: original) { $0.destination = "there" }.edit == .change("a", MachineChange(destination: try RemoteDestination("there"))))
    }

    /// The checkbox is one of the fields.
    @Test func savingSwitchesTheMachineOnlyWhenTheCheckboxSaysSo() {
        let on = Self.machines[0]
        let off = RemoteMachine.sample(name: "d", isEnabled: false)

        #expect(draft(of: on).isEnabled)
        #expect(draft(of: on) { $0.isEnabled = false }.edit == .change("a", MachineChange(isEnabled: false)))
        #expect(draft(of: on) { $0.isEnabled = false; $0.kind = .mac }.edit == .change("a", MachineChange(kind: .mac, isEnabled: false)))
        #expect(!draft(of: off).isEnabled)
        #expect(draft(of: off).edit == nil)
        #expect(draft(of: off) { $0.name = "e" }.edit == .change("d", MachineChange(name: "e")))
        #expect(draft(of: off) { $0.isEnabled = true }.edit == .change("d", MachineChange(isEnabled: true)))
        #expect(draft { $0.name = "e"; $0.destination = "there" }.isEnabled)
    }

    /// Switched off in the sidebar while the sheet is up: the checkbox shows it, ticking it
    /// again is a change, and what was typed stays.
    @Test func checkboxFollowsWhatIsSwitchedElsewhere() {
        var draft = draft(of: Self.machines[0]) { $0.name = "c" }

        draft.follow(isEnabled: false)
        #expect(!draft.isEnabled)
        #expect(draft.edit == .change("a", MachineChange(name: "c")))

        draft.isEnabled = true
        #expect(draft.edit == .change("a", MachineChange(name: "c", isEnabled: true)))
    }

    @Test func checkboxKeepsWhatThePersonSaidWhileNothingChangesElsewhere() {
        var draft = draft(of: Self.machines[0]) { $0.isEnabled = false }

        draft.follow(isEnabled: true)
        #expect(!draft.isEnabled)
    }

    @Test func sheetIsCalledAsItsMachineWas() {
        #expect(draft { $0.name = "c" }.title == "New Machine")
        #expect(draft(of: Self.machines[0]) { $0.name = "c" }.title == "a")
    }

    @Test func otherNameIsToldAsLongAsItIsOne() {
        let original = Self.machines[0]

        #expect(!draft(of: original).renames)
        #expect(draft(of: original) { $0.name = "c" }.renames)
        #expect(!draft(of: original) { $0.name = "" }.renames)
        #expect(!draft(of: original) { $0.name = "b" }.renames)
    }
}
