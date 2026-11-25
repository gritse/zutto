//
//  KeybindingsTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// Which key each command is on: the defaults, and what `keybind` lines do to them.
struct KeybindingsTests {
    private func stroke(_ trigger: String) -> KeyStroke? {
        KeyStroke(trigger: trigger)
    }

    // MARK: Defaults

    @Test(arguments: [
        (AppCommand.newTab, "cmd+t"),
        (.newWorkspace, "cmd+n"),
        (.closeTab, "cmd+w"),
        (.closeWorkspace, "cmd+alt+w"),
        (.closeWindow, "cmd+shift+w"),
        (.toggleSidebar, "cmd+b"),
        (.nextTab, "cmd+shift+]"),
        (.previousTab, "cmd+shift+["),
        (.goToTab(1), "cmd+1"),
        (.goToTab(8), "cmd+8"),
        (.lastTab, "cmd+9"),
        (.nextWorkspace, "cmd+alt+down"),
        (.previousWorkspace, "cmd+alt+up"),
    ])
    func commandHasItsDefaultKey(command: AppCommand, trigger: String) {
        #expect(Keybindings()[command] == stroke(trigger))
    }

    @Test func everyCommandHasADefaultKey() {
        let commands: [AppCommand] = [
            .newTab, .newWorkspace, .closeTab, .closeWorkspace, .closeWindow, .toggleSidebar,
            .nextTab, .previousTab, .lastTab, .nextWorkspace, .previousWorkspace,
        ] + AppCommand.tabPositions.map(AppCommand.goToTab)

        #expect(commands.allSatisfy { Keybindings()[$0] != nil })
    }

    @Test func defaultsHaveNothingUnreadable() {
        #expect(Keybindings().unreadable.isEmpty)
    }

    // MARK: Lines from the config

    @Test func lineMovesTheCommandToItsNewKey() {
        let keybindings = Keybindings(lines: ["cmd+shift+n=new_workspace"])

        #expect(keybindings[.newWorkspace] == stroke("cmd+shift+n"))
    }

    @Test func movedCommandNoLongerAnswersToItsDefaultKey() {
        let keybindings = Keybindings(lines: ["ctrl+tab=next_tab"])

        // One key per command: the menu item shows the new one, and ⇧⌘] is free again.
        #expect(keybindings[.nextTab] == stroke("ctrl+tab"))
        #expect(keybindings[.previousTab] == stroke("cmd+shift+["))
    }

    @Test func keyTakenFromAnotherCommandLeavesThatCommandWithoutOne() {
        let keybindings = Keybindings(lines: ["cmd+b=new_tab"])

        #expect(keybindings[.newTab] == stroke("cmd+b"))
        #expect(keybindings[.toggleSidebar] == nil)
    }

    @Test func laterLineWinsOverAnEarlierOne() {
        let keybindings = Keybindings(lines: ["cmd+k=toggle_sidebar", "cmd+j=toggle_sidebar"])

        #expect(keybindings[.toggleSidebar] == stroke("cmd+j"))
    }

    @Test func unbindTakesTheKeyAwayFromItsCommand() {
        let keybindings = Keybindings(lines: ["cmd+b=unbind"])

        #expect(keybindings[.toggleSidebar] == nil)
        #expect(keybindings.unreadable.isEmpty)
    }

    @Test func unbindingAKeyNoCommandHasChangesNothing() {
        #expect(Keybindings(lines: ["cmd+k=unbind"]) == Keybindings())
    }

    @Test func numberedTabCanBeMoved() {
        let keybindings = Keybindings(lines: ["ctrl+3=goto_tab:3"])

        #expect(keybindings[.goToTab(3)] == stroke("ctrl+3"))
    }

    @Test func equalsSignCanBeTheKey() {
        let keybindings = Keybindings(lines: ["cmd+==new_tab"])

        #expect(keybindings[.newTab] == stroke("cmd+="))
    }

    @Test func spaceAroundTheCommandNameIsIgnored() {
        let keybindings = Keybindings(lines: ["cmd+k= toggle_sidebar "])

        #expect(keybindings[.toggleSidebar] == stroke("cmd+k"))
    }

    // MARK: Lines that cannot be read

    @Test(arguments: [
        "cmd+k",
        "cmd+k=",
        "cmd+k=no_such_command",
        "nosuchkey=new_tab",
        "k=new_tab",
        "cmd+k=goto_tab:9",
        "cmd+k=goto_tab:zero",
    ])
    func unreadableLineIsRecordedAndChangesNothing(line: String) {
        let keybindings = Keybindings(lines: [line])

        #expect(keybindings.unreadable == [line])
        #expect(keybindings[.newTab] == stroke("cmd+t"))
        #expect(keybindings[.toggleSidebar] == stroke("cmd+b"))
    }

    @Test func readableLinesStillApplyBesideAnUnreadableOne() {
        let keybindings = Keybindings(lines: ["garbage", "cmd+k=toggle_sidebar"])

        #expect(keybindings.unreadable == ["garbage"])
        #expect(keybindings[.toggleSidebar] == stroke("cmd+k"))
    }

    // MARK: Through the config

    @Test func configReadsItsKeybindLines() {
        let config = Config(values: ["keybind": ["cmd+k=toggle_sidebar"], "font-size": ["14"]])

        #expect(config.keybindings[.toggleSidebar] == stroke("cmd+k"))
    }

    @Test func configWithoutKeybindLinesHasTheDefaults() {
        #expect(Config().keybindings == Keybindings())
    }
}
