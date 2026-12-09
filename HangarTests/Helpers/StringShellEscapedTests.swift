//
//  StringShellEscapedTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct StringShellEscapedTests {
    @Test func plainPathStaysAsItIs() {
        #expect("/Users/me/notes.txt".shellEscaped == "/Users/me/notes.txt")
    }

    @Test func spacesGetABackslash() {
        let path = "/Users/me/Desktop/Screenshot 2026-12-08 at 21.32.58.png"

        #expect(path.shellEscaped == #"/Users/me/Desktop/Screenshot\ 2026-12-08\ at\ 21.32.58.png"#)
    }

    @Test func everyShellSpecialGetsABackslash() {
        let text = "a\\b c(d)e[f]g{h}i<j>k\"l'm`n!o#p$q&r;s|t*u?v\tw"
        let expected = "a\\\\b\\ c\\(d\\)e\\[f\\]g\\{h\\}i\\<j\\>k\\\"l\\'m\\`n\\!o\\#p\\$q\\&r\\;s\\|t\\*u\\?v\\\tw"

        #expect(text.shellEscaped == expected)
    }

    @Test func lettersBeyondAsciiStayAsTheyAre() {
        #expect("/tmp/Zdjęcie ü.png".shellEscaped == #"/tmp/Zdjęcie\ ü.png"#)
    }
}
