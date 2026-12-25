//
//  StringShellEscapedTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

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

    /// A shell goes by Unicode scalars: a character it reads as more than itself is
    /// escaped also with a combining mark after it, where it is another character to
    /// Swift.
    @Test func specialCharacterWithACombiningMarkAfterItGetsABackslash() {
        #expect("a b\u{301}".shellEscaped == "a\\ b\u{301}")
        #expect("a \u{301}b".shellEscaped == "a\\ \u{301}b")
        #expect("it'\u{301}s".shellEscaped == "it\\'\u{301}s")
        #expect("a;\u{200D}b".shellEscaped == "a\\;\u{200D}b")
        #expect("$\u{301}x".shellEscaped.unicodeScalars.elementsEqual("\\$\u{301}x".unicodeScalars))
    }

    @Test func lettersBeyondAsciiStayAsTheyAre() {
        #expect("/tmp/Zdjęcie ü.png".shellEscaped == #"/tmp/Zdjęcie\ ü.png"#)
    }

    /// A control character other than a tab makes a text no word of a shell's line:
    /// every one of them, also those beyond ASCII, and wherever it stands.
    @Test func controlCharactersBesidesATabAreFound() {
        for text in ["a\nb", "a\rb", "\u{1B}[31m", "a\u{7F}", "\u{0}a", "a\u{85}b", "a\u{9B}b", "a\u{8}b", "e\u{301}\n"] {
            #expect(text.hasControlCharacterBesidesATab, "\(text.debugDescription)")
        }

        for text in ["", "plain", "a\tb", "two words", "za\u{17C}\u{F3}\u{142}\u{107}", "e\u{301}", "\u{1F642}", "a\u{200D}b", "a\u{A0}b"] {
            #expect(!text.hasControlCharacterBesidesATab, "\(text.debugDescription)")
        }
    }
}
