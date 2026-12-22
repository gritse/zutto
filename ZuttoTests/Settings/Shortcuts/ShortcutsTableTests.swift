//
//  ShortcutsTableTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the Shortcuts tab lists.
struct ShortcutsTableTests {
    @Test func everyCommandIsListedOnce() {
        let commands = ShortcutsTable.sections.flatMap(\.commands)

        #expect(Set(commands) == AppCommand.all)
        #expect(commands.count == AppCommand.all.count)
        #expect(Set(ShortcutsTable.sections.map(\.id)).count == ShortcutsTable.sections.count)
    }

    @Test func linesThatAreNoCommandsAreShownAsTheyAreWritten() {
        let table = ShortcutsTable(config: Config(values: [
            "keybind": ["cmd+j=text:x", "cmd+t=unbind", "cmd+y=new_folder", "what", "k=new_tab"],
        ]))

        #expect(table.textLines.map(\.text) == ["cmd+j=text:x"])
        #expect(table.unreadableLines.map(\.text) == ["what", "k=new_tab"])
        #expect(Set((table.textLines + table.unreadableLines).map(\.id)).count == 3)
    }

    @Test func commandOnOtherKeysThanItsOwnIsChanged() {
        let table = ShortcutsTable(config: Config(values: ["keybind": ["cmd+j=new_tab", "cmd+k=unbind"]]))

        #expect(table.isChanged(.newTab))
        #expect(table.isChanged(.clearScreen))
        #expect(!table.isChanged(.closeTab))
        #expect(!table.isChanged(.unsplitAll))
        #expect(ShortcutsTable.defaultKeys(of: .newTab) == KeyStroke(trigger: "cmd+t"))
    }
}
