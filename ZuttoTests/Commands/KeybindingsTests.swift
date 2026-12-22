//
//  KeybindingsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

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
        (.clearScreen, "cmd+k"),
        (.nextTab, "cmd+shift+]"),
        (.previousTab, "cmd+shift+["),
        (.goToTab(1), "cmd+1"),
        (.goToTab(8), "cmd+8"),
        (.lastTab, "cmd+9"),
        (.nextWorkspace, "cmd+alt+down"),
        (.previousWorkspace, "cmd+alt+up"),
        (.reloadConfig, "cmd+shift+,"),
        (.openSettings, "cmd+,"),
    ])
    func commandHasItsDefaultKey(command: AppCommand, trigger: String) {
        #expect(Keybindings()[command] == stroke(trigger))
    }

    @Test func everyCommandHasADefaultKey() {
        let commands: [AppCommand] = [
            .newTab, .newWorkspace, .closeTab, .closeWorkspace, .closeWindow, .toggleSidebar,
            .clearScreen, .nextTab, .previousTab, .lastTab, .nextWorkspace, .previousWorkspace,
            .reloadConfig, .openSettings,
        ] + AppCommand.tabPositions.map(AppCommand.goToTab)

        #expect(commands.allSatisfy { Keybindings()[$0] != nil })
    }

    @Test func defaultsHaveNothingUnreadable() {
        #expect(Keybindings().unreadable.isEmpty)
    }

    /// "Edit Config File…" has none of its own, and is where a person's own line puts it.
    @Test func editingTheConfigFileIsOnThePersonsKeyAlone() {
        #expect(Keybindings()[.openConfig] == nil)

        let moved = Keybindings(lines: ["cmd+;=open_config"])

        #expect(moved[.openConfig] == stroke("cmd+;"))
        #expect(moved[.openSettings] == stroke("cmd+,"))

        let kept = Keybindings(lines: ["cmd+,=open_config"])

        #expect(kept[.openConfig] == stroke("cmd+,"))
        #expect(kept[.openSettings] == nil)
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
        #expect(Keybindings(lines: ["cmd+j=unbind"]) == Keybindings())
    }

    @Test func numberedTabCanBeMoved() {
        let keybindings = Keybindings(lines: ["ctrl+3=goto_tab:3"])

        #expect(keybindings[.goToTab(3)] == stroke("ctrl+3"))
    }

    @Test func equalsSignCanBeTheKey() {
        let keybindings = Keybindings(lines: ["cmd+==new_tab"])

        #expect(keybindings[.newTab] == stroke("cmd+="))
    }

    @Test func plusSignCanBeTheKey() {
        let keybindings = Keybindings(lines: ["cmd++=new_tab"])

        #expect(keybindings[.newTab] == stroke("cmd++"))
    }

    @Test func spaceAroundTheCommandNameIsIgnored() {
        let keybindings = Keybindings(lines: ["cmd+k= toggle_sidebar "])

        #expect(keybindings[.toggleSidebar] == stroke("cmd+k"))
    }

    // MARK: The keys that select a tab

    @Test func tabIsSelectedByTheKeysOfItsPosition() {
        let keybindings = Keybindings()

        #expect(keybindings.stroke(forTabAt: 1, isLast: false) == stroke("cmd+1"))
        #expect(keybindings.stroke(forTabAt: 8, isLast: false) == stroke("cmd+8"))
    }

    @Test func lastTabWithAPositionKeepsTheKeysOfItsPosition() {
        #expect(Keybindings().stroke(forTabAt: 4, isLast: true) == stroke("cmd+4"))
    }

    @Test func lastTabPastTheNumberedOnesHasTheKeysOfLastTab() {
        #expect(Keybindings().stroke(forTabAt: 12, isLast: true) == stroke("cmd+9"))
    }

    @Test func tabPastTheNumberedOnesThatIsNotLastHasNoKeys() {
        #expect(Keybindings().stroke(forTabAt: 9, isLast: false) == nil)
    }

    @Test func movedKeysOfAPositionAreTheOnesShown() {
        let keybindings = Keybindings(lines: ["ctrl+2=goto_tab:2"])

        #expect(keybindings.stroke(forTabAt: 2, isLast: false) == stroke("ctrl+2"))
    }

    @Test func positionWithoutKeysFallsBackToLastTabOnlyWhenItIsLast() {
        let keybindings = Keybindings(lines: ["cmd+2=unbind"])

        #expect(keybindings.stroke(forTabAt: 2, isLast: false) == nil)
        #expect(keybindings.stroke(forTabAt: 2, isLast: true) == stroke("cmd+9"))
    }

    // MARK: Keys that type into the shell

    @Test(arguments: [
        ("cmd+backspace", "\u{15}"),
        ("cmd+left", "\u{01}"),
        ("cmd+right", "\u{05}"),
        ("alt+left", "\u{1B}b"),
        ("alt+right", "\u{1B}f"),
    ])
    func keyTypesItsDefaultText(trigger: String, text: String) throws {
        let stroke = try #require(stroke(trigger))

        #expect(Keybindings().text(for: stroke) == text)
    }

    @Test func keyWithoutTextTypesNothing() throws {
        let stroke = try #require(stroke("cmd+t"))

        #expect(Keybindings().text(for: stroke) == nil)
    }

    @Test func lineMakesAKeyTypeText() throws {
        let keybindings = Keybindings(lines: ["shift+enter=text:\\n"])
        let stroke = try #require(stroke("shift+enter"))

        #expect(keybindings.text(for: stroke) == "\n")
        #expect(keybindings.unreadable.isEmpty)
    }

    @Test(arguments: [
        ("cmd+e=text:a=b", "cmd+e", "a=b"),
        ("cmd+e=text:export FOO=bar\\n", "cmd+e", "export FOO=bar\n"),
        ("cmd+e=text:git log --format=%h", "cmd+e", "git log --format=%h"),
        ("cmd+==text:a=b", "cmd+=", "a=b"),
        ("cmd+==text:=", "cmd+=", "="),
        ("cmd++=text:1+1=2", "cmd++", "1+1=2"),
    ])
    func textToTypeCanHoldAnEqualsSign(line: String, trigger: String, text: String) throws {
        let keybindings = Keybindings(lines: [line])

        #expect(keybindings.text(for: try #require(stroke(trigger))) == text)
        #expect(keybindings.unreadable.isEmpty)
    }

    @Test func severalKeysCanTypeTheSameText() throws {
        let keybindings = Keybindings(lines: ["ctrl+backspace=text:\\x15"])

        #expect(keybindings.text(for: try #require(stroke("ctrl+backspace"))) == "\u{15}")
        #expect(keybindings.text(for: try #require(stroke("cmd+backspace"))) == "\u{15}")
    }

    @Test func keyGivenToTextIsTakenFromItsCommand() throws {
        let keybindings = Keybindings(lines: ["cmd+b=text:hello"])

        #expect(keybindings.text(for: try #require(stroke("cmd+b"))) == "hello")
        #expect(keybindings[.toggleSidebar] == nil)
    }

    @Test func keyGivenToACommandNoLongerTypesItsText() throws {
        let keybindings = Keybindings(lines: ["cmd+backspace=close_tab"])

        #expect(keybindings[.closeTab] == stroke("cmd+backspace"))
        #expect(keybindings.text(for: try #require(stroke("cmd+backspace"))) == nil)
    }

    @Test func unbindStopsAKeyFromTypingText() throws {
        let keybindings = Keybindings(lines: ["cmd+backspace=unbind"])

        #expect(keybindings.text(for: try #require(stroke("cmd+backspace"))) == nil)
        #expect(keybindings.unreadable.isEmpty)
    }

    @Test(arguments: ["k=text:x", "shift+k=text:x", "enter=text:x", "up=esc:x"])
    func plainTypingCannotBeBoundToText(line: String) {
        // The shell would never get the key.
        #expect(Keybindings(lines: [line]).unreadable == [line])
    }

    // MARK: Lines that cannot be read

    @Test(arguments: [
        "cmd+k",
        "cmd+k=",
        "cmd+k=no_such_command",
        "nosuchkey=new_tab",
        "k=new_tab",
        "shift+enter=new_tab",
        "cmd+k=text:",
        "cmd+k=text:\\q",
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

    @Test func commandNamedWithAParameterCanBeBound() {
        let keybindings = Keybindings(lines: ["cmd+shift+o=close_tab:other", "cmd+shift+r=close_tab:right"])

        #expect(keybindings[.closeOtherTabs] == KeyStroke(trigger: "cmd+shift+o"))
        #expect(keybindings[.closeTabsToTheRight] == KeyStroke(trigger: "cmd+shift+r"))
        #expect(keybindings.unreadable.isEmpty)
    }

    @Test func closingSeveralTabsHasNoKeyByDefault() {
        #expect(Keybindings()[.closeOtherTabs] == nil)
        #expect(Keybindings()[.closeTabsToTheRight] == nil)
    }

    @Test func searchIsOnTheSystemsFindKeys() {
        let keybindings = Keybindings()

        #expect(keybindings[.startSearch] == KeyStroke(trigger: "cmd+f"))
        #expect(keybindings[.endSearch] == KeyStroke(trigger: "cmd+shift+f"))
        #expect(keybindings[.searchSelection] == KeyStroke(trigger: "cmd+e"))
        #expect(keybindings[.navigateSearch(.next)] == KeyStroke(trigger: "cmd+g"))
        #expect(keybindings[.navigateSearch(.previous)] == KeyStroke(trigger: "cmd+shift+g"))
        #expect(keybindings.unreadable.isEmpty)
    }

    @Test func searchCommandsCanBeMovedToOtherKeys() {
        let keybindings = Keybindings(lines: ["cmd+alt+f=start_search", "cmd+]=navigate_search:next"])

        #expect(keybindings[.startSearch] == KeyStroke(trigger: "cmd+alt+f"))
        #expect(keybindings[.navigateSearch(.next)] == KeyStroke(trigger: "cmd+]"))
        #expect(keybindings[.navigateSearch(.previous)] == KeyStroke(trigger: "cmd+shift+g"))
    }
}
