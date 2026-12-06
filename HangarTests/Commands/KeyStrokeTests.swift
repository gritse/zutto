//
//  KeyStrokeTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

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

    @Test func keyWithoutModifiersIsRead() {
        #expect(KeyStroke(trigger: "enter") == KeyStroke(.enter, modifiers: []))
    }

    @Test(arguments: ["a", "shift+a", "enter", "up", "space"])
    func plainTypingIsRecognised(trigger: String) {
        // A key alone, or a character with only Shift, is what the person types.
        #expect(KeyStroke(trigger: trigger)?.isTyping == true)
    }

    @Test(arguments: ["shift+enter", "shift+tab", "cmd+a", "ctrl+a", "alt+left", "cmd+shift+a"])
    func keyWithAModifierThatDoesNotTypeIsNotTyping(trigger: String) {
        #expect(KeyStroke(trigger: trigger)?.isTyping == false)
    }

    @Test(arguments: [("cmd+a", true), ("ctrl+a", true), ("alt+a", true), ("shift+enter", false), ("enter", false)])
    func commandModifierIsCommandControlOrOption(trigger: String, expected: Bool) {
        #expect(KeyStroke(trigger: trigger)?.hasCommandModifier == expected)
    }

    @Test(arguments: [
        ("cmd+1", "⌘1"),
        ("cmd+shift+]", "⇧⌘]"),
        ("cmd+alt+down", "⌥⌘↓"),
        ("ctrl+tab", "⌃⇥"),
        ("cmd+shift+ctrl+alt+k", "⌃⌥⇧⌘K"),
        ("cmd+backspace", "⌘⌫"),
        ("shift+enter", "⇧↩"),
        ("cmd+escape", "⌘⎋"),
        ("ctrl+space", "⌃␣"),
        ("cmd+left", "⌘←"),
    ])
    func strokeIsWrittenTheWayTheMacWritesIt(trigger: String, symbols: String) {
        #expect(KeyStroke(trigger: trigger)?.symbols == symbols)
    }

    @Test(arguments: ["", "cmd", "cmd+", "cmd+nosuchkey", "f5", "hyper+a", "cmd+a+b"])
    func whatIsNotAKeyStrokeIsRefused(trigger: String) {
        #expect(KeyStroke(trigger: trigger) == nil)
    }
}
