//
//  KeyActionTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// Reading what a `keybind` line gives a key to do: the part after the `=`.
struct KeyActionTests {
    @Test func commandNameIsACommand() {
        #expect(KeyAction(configName: "new_tab") == .command(.newTab))
        #expect(KeyAction(configName: "goto_tab:3") == .command(.goToTab(3)))
    }

    @Test func unbindIsUnbind() {
        #expect(KeyAction(configName: "unbind") == .unbind)
    }

    @Test(arguments: [
        ("text:hello", "hello"),
        ("text:\\x15", "\u{15}"),
        ("text:\\n", "\n"),
        ("text:\\r", "\r"),
        ("text:\\t", "\t"),
        ("text:a\\\\b", "a\\b"),
        ("text:\\'\\\"", "'\""),
        ("text:\\u{1b}[A", "\u{1B}[A"),
        ("text:\\x1b\\x5b", "\u{1B}["),
        ("text:a:b", "a:b"),
        ("esc:b", "\u{1B}b"),
        ("csi:A", "\u{1B}[A"),
    ])
    func textActionSendsItsText(name: String, text: String) {
        #expect(KeyAction(configName: name) == .text(text))
    }

    @Test(arguments: ["text:", "esc:", "text:\\q", "text:\\x1", "text:\\xzz", "text:\\u{", "text:\\u{zz}", "text:\\", "paste:x", "fly"])
    func whatIsNotAnActionIsRefused(name: String) {
        #expect(KeyAction(configName: name) == nil)
    }
}
