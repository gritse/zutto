//
//  KeyStrokeWritingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Keys and commands as a `keybind` line writes them: what is written reads back.
struct KeyStrokeWritingTests {
    @Test func everyKeyWithEveryModifierReadsBack() {
        let keys: [Key] = [.upArrow, .downArrow, .leftArrow, .rightArrow, .tab, .enter, .escape, .space, .delete]
            + "abcz019[]-=,./\\;'`+éя".map(Key.character)

        for key in keys {
            for modifiers in 0..<16 {
                let stroke = KeyStroke(key, modifiers: KeyStroke.Modifiers(rawValue: modifiers))

                #expect(KeyStroke(trigger: stroke.configTrigger) == stroke, "\(stroke.configTrigger)")
            }
        }
    }

    @Test func strokeIsWrittenAsTheDefaultsAre() {
        #expect(KeyStroke(trigger: "option+shift+super+w")?.configTrigger == "cmd+alt+shift+w")
        #expect(KeyStroke(trigger: "alt+arrow_left")?.configTrigger == "alt+left")
    }

    @Test func everyCommandReadsBackByItsName() {
        for command in AppCommand.all {
            #expect(AppCommand(configName: command.configName) == command)
        }

        #expect(AppCommand.closeTab.configName == "close_tab")
    }

    @Test func commandOnTheKeysIsFound() {
        let keybindings = Keybindings(lines: ["cmd+j=new_tab"])

        #expect(keybindings.command(on: KeyStroke(.character("j"), modifiers: .command)) == .newTab)
        #expect(keybindings.command(on: KeyStroke(.character("t"), modifiers: .command)) == nil)
        #expect(keybindings.command(on: KeyStroke(.delete, modifiers: .command)) == nil)
    }
}
