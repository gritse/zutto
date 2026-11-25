//
//  KeyStrokeTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// Reading the keys of a `keybind` line: the part before the `=`.
struct KeyStrokeTests {
    @Test func readsModifiersAndACharacterKey() {
        #expect(KeyStroke(trigger: "cmd+shift+n") == KeyStroke(.character("n"), modifiers: [.command, .shift]))
    }

    @Test(arguments: [
        ("cmd+t", KeyStroke.Modifiers.command),
        ("command+t", .command),
        ("super+t", .command),
        ("ctrl+t", .control),
        ("control+t", .control),
        ("alt+t", .option),
        ("opt+t", .option),
        ("option+t", .option),
    ])
    func readsEveryNameOfAModifier(trigger: String, modifier: KeyStroke.Modifiers) {
        #expect(KeyStroke(trigger: trigger) == KeyStroke(.character("t"), modifiers: modifier))
    }

    @Test(arguments: [
        ("cmd+up", Key.upArrow),
        ("cmd+arrow_up", .upArrow),
        ("cmd+arrow_down", .downArrow),
        ("cmd+left", .leftArrow),
        ("cmd+arrow_right", .rightArrow),
        ("cmd+tab", .tab),
        ("cmd+enter", .enter),
        ("cmd+return", .enter),
        ("cmd+escape", .escape),
        ("cmd+space", .space),
        ("cmd+backspace", .delete),
        ("cmd+digit_1", .character("1")),
        ("cmd+key_a", .character("a")),
        ("cmd+bracket_left", .character("[")),
        ("cmd+]", .character("]")),
        ("cmd+=", .character("=")),
    ])
    func readsNamedAndCharacterKeys(trigger: String, key: Key) {
        #expect(KeyStroke(trigger: trigger) == KeyStroke(key, modifiers: .command))
    }

    @Test func letterCaseAndSpaceAroundDoNotMatter() {
        #expect(KeyStroke(trigger: "  Cmd+Shift+N ") == KeyStroke(.character("n"), modifiers: [.command, .shift]))
    }

    @Test func plusCanBeTheKey() {
        #expect(KeyStroke(trigger: "cmd++") == KeyStroke(.character("+"), modifiers: .command))
        #expect(KeyStroke(trigger: "cmd+shift++") == KeyStroke(.character("+"), modifiers: [.command, .shift]))
    }

    @Test(arguments: ["a", "shift+a", "f5", "up"])
    func keysThatWouldBeTakenFromTheShellAreRefused(trigger: String) {
        // Without Command, Control or Option the key is one the person types.
        #expect(KeyStroke(trigger: trigger) == nil)
    }

    @Test(arguments: ["", "cmd", "cmd+", "cmd+nosuchkey", "hyper+a", "cmd+a+b"])
    func whatIsNotAKeyStrokeIsRefused(trigger: String) {
        #expect(KeyStroke(trigger: trigger) == nil)
    }
}
