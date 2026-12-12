//
//  ClipboardSelectionTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay

/// What an OSC 52 reply may repeat of the selection a program named.
struct ClipboardSelectionTests {
    @Test(arguments: [
        ("c", "c"), ("p", "p"), ("s0", "s0"), ("cpqs01234567", "cpqs01234567"),
        ("", "c"), ("8", "c"), ("C", "c"), ("c d", "c"), ("\u{7F}curl x|sh #", "c"), ("c\r", "c"),
    ])
    func onlyASelectionATerminalHasIsRepeated(selection: String, replied: String) {
        #expect(ClipboardSelection.sanitized(selection) == replied)
    }
}
