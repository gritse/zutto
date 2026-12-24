//
//  ListedProgramTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay

/// A program the person listed to come back with its tab, as values: which process
/// is one, what is kept of its arguments, and the line that starts it again.
struct ListedProgramTests {
    private static let listed = ["lazygit", "tui.py", "wrapper.sh"]

    /// The line for arguments whose script, if they name one, cannot be run by
    /// itself.
    private static func line(for arguments: [String], among programs: [String]) -> String? {
        ListedProgram.line(for: arguments, among: programs) { _ in false }
    }

    @Test func aProgramIsMatchedByTheLastPartOfItsFirstArgument() {
        #expect(ListedProgram.name(in: ["lazygit"], among: Self.listed) == "lazygit")
        #expect(ListedProgram.name(in: ["/opt/homebrew/bin/lazygit", "--debug"], among: Self.listed) == "lazygit")
        #expect(ListedProgram.name(in: ["./lazygit"], among: Self.listed) == "lazygit")

        #expect(ListedProgram.name(in: ["lazygit2"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["Lazygit"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["lazygit/"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["-zsh"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: [], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["lazygit"], among: []) == nil)
    }

    /// A listed program named after another program is that program's argument.
    @Test func anArgumentThatNamesAListedProgramIsNoMatch() {
        #expect(ListedProgram.name(in: ["vim", "lazygit"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["sudo", "lazygit"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["env", "/usr/bin/lazygit"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["python3", "run.py", "tui.py"], among: Self.listed) == nil)
    }

    /// An interpreter's script is the program, by its own name, whatever version the
    /// interpreter says after its own; a Mac calls its python `Python`. An option
    /// after the interpreter is no script.
    @Test func anInterpretersScriptIsMatchedByItsName() {
        #expect(ListedProgram.name(in: ["python3", "tui.py", "two words"], among: Self.listed) == "tui.py")
        #expect(ListedProgram.name(in: ["/usr/bin/python3.12", "/home/me/bin/tui.py"], among: Self.listed) == "tui.py")
        #expect(ListedProgram.name(in: ["/bin/bash", "./wrapper.sh"], among: Self.listed) == "wrapper.sh")
        #expect(ListedProgram.name(in: ["/opt/Python.app/Contents/MacOS/Python", "./tui.py"], among: Self.listed) == "tui.py")

        for interpreter in ["python", "node", "nodejs", "ruby", "perl", "sh", "bash", "zsh", "dash", "ksh", "fish", "ruby3.3", "node22"] {
            #expect(ListedProgram.name(in: [interpreter, "tui.py"], among: Self.listed) == "tui.py", "\(interpreter)")
        }

        #expect(ListedProgram.name(in: ["python3", "-m", "tui.py"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["python3", "-u", "tui.py"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["python3"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["pythonista", "tui.py"], among: Self.listed) == nil)
        #expect(ListedProgram.name(in: ["3.12", "tui.py"], among: Self.listed) == nil)
    }

    /// Arguments are kept whole or not at all, never cut.
    @Test func argumentsThatCannotBeTypedAreNotKept() {
        #expect(ListedProgram.kept(["lazygit", "--path", "my repo", "żółw", ""], among: Self.listed) == ["lazygit", "--path", "my repo", "żółw", ""])

        #expect(ListedProgram.kept(["vim", "lazygit"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", "two\nlines"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", "a\tb"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", "\u{1B}[0m"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", "\u{7F}"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", "\u{9B}"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", "not UTF-8: \u{FFFD}"], among: Self.listed) == nil)
        #expect(ListedProgram.kept(["lazygit", #"C:\repo"#], among: Self.listed) == nil)

        // The line is `command lazygit ` and the argument: 16 bytes and 984 are 1000.
        #expect(ListedProgram.kept(["lazygit", String(repeating: "a", count: 984)], among: Self.listed) != nil)
        #expect(ListedProgram.kept(["lazygit", String(repeating: "a", count: 985)], among: Self.listed) == nil)

        // What the quotes add counts: each of these is four bytes in the line.
        #expect(ListedProgram.kept(["lazygit", String(repeating: "'", count: 245)], among: Self.listed) != nil)
        #expect(ListedProgram.kept(["lazygit", String(repeating: "'", count: 246)], among: Self.listed) == nil)

        #expect(ListedProgram.kept(["lazygit"] + Array(repeating: "a", count: 63), among: Self.listed)?.count == 64)
        #expect(ListedProgram.kept(["lazygit"] + Array(repeating: "a", count: 64), among: Self.listed) == nil)
    }

    /// A program alone is typed as it was started, so that the person's function or
    /// alias for it applies; one with arguments has `command` in front, so that
    /// neither adds its own to them again.
    @Test func aProgramAloneIsTypedBareAndOneWithArgumentsBehindCommand() {
        #expect(Self.line(for: ["lazygit"], among: Self.listed) == "lazygit")
        #expect(Self.line(for: ["/opt/homebrew/bin/lazygit"], among: Self.listed) == "/opt/homebrew/bin/lazygit")
        #expect(Self.line(for: ["/Users/me/my tools/lazygit"], among: Self.listed) == "'/Users/me/my tools/lazygit'")
        #expect(Self.line(for: ["a=b/lazygit"], among: Self.listed) == "'a=b/lazygit'")

        #expect(Self.line(for: ["lazygit", "--debug"], among: Self.listed) == "command lazygit --debug")
        #expect(Self.line(for: ["python3", "tui.py", "two words"], among: Self.listed) == "command python3 tui.py 'two words'")
        #expect(Self.line(for: ["/bin/bash", "./wrapper.sh"], among: Self.listed) == "command /bin/bash ./wrapper.sh")

        // What cannot be kept is not typed either, also when a file said it.
        #expect(Self.line(for: ["lazygit", "two\nlines"], among: Self.listed) == nil)
        #expect(Self.line(for: [], among: Self.listed) == nil)
    }

    /// A script that the arguments name with its folder, and that can be run, is
    /// typed by itself, with what came after it: its first line chooses the
    /// interpreter again, whose path, as a Mac says its python, an update may take
    /// away.
    @Test func aScriptThatCanBeRunIsTypedWithoutItsInterpreter() {
        var asked: [String] = []

        let runs: (String) -> Bool = { script in
            asked.append(script)

            return true
        }

        #expect(ListedProgram.line(for: ["/bin/bash", "./wrapper.sh"], among: Self.listed, canRun: runs) == "./wrapper.sh")
        #expect(ListedProgram.line(for: ["/opt/Python.app/Contents/MacOS/Python", "/opt/homebrew/bin/tui.py", "--x", "two words"], among: Self.listed, canRun: runs) == "command /opt/homebrew/bin/tui.py --x 'two words'")
        #expect(ListedProgram.line(for: ["/usr/bin/python3", "my tools/tui.py"], among: Self.listed, canRun: runs) == "'my tools/tui.py'")
        #expect(asked == ["./wrapper.sh", "/opt/homebrew/bin/tui.py", "my tools/tui.py"])
    }

    /// An interpreter the system said by its name alone is one the person typed: it
    /// stays in front of its script, and nobody is asked whether the script can be
    /// run.
    @Test func anInterpreterThePersonChoseStays() {
        var asked: [String] = []

        let runs: (String) -> Bool = { script in
            asked.append(script)

            return true
        }

        #expect(ListedProgram.line(for: ["bash", "./wrapper.sh"], among: Self.listed, canRun: runs) == "command bash ./wrapper.sh")
        #expect(ListedProgram.line(for: ["python3", "my tools/tui.py", "x"], among: Self.listed, canRun: runs) == "command python3 'my tools/tui.py' x")
        #expect(ListedProgram.line(for: ["bin/python3", "./tui.py"], among: Self.listed, canRun: runs) == "command bin/python3 ./tui.py")
        #expect(asked.isEmpty)
    }

    /// No line is longer than a terminal keeps of what is typed before its shell
    /// reads: longer ones are not kept, so none is typed.
    @Test func noLineIsLongerThanATerminalKeeps() throws {
        let longest = ["lazygit", String(repeating: "a", count: 984)]
        let line = try #require(ListedProgram.line(for: longest, among: Self.listed) { _ in false })

        #expect(line.utf8.count == ListedProgram.mostLineBytes)
        #expect(ListedProgram.line(for: ["lazygit", String(repeating: "a", count: 985)], among: Self.listed) { _ in false } == nil)
        #expect(ListedProgram.mostLineBytes < 1024)
    }

    /// A script named without its folder is found by no shell, so its interpreter is
    /// typed, as the system said it, and nobody is asked whether it can be run; and a
    /// program kept by its own name is no script, whatever comes after it.
    @Test func aScriptNamedWithoutItsFolderIsTypedWithItsInterpreter() {
        var asked: [String] = []

        let runs: (String) -> Bool = { script in
            asked.append(script)

            return true
        }

        #expect(ListedProgram.line(for: ["python3", "tui.py", "two words"], among: Self.listed, canRun: runs) == "command python3 tui.py 'two words'")
        #expect(ListedProgram.line(for: ["/opt/Python.app/Contents/MacOS/Python", "tui.py"], among: Self.listed, canRun: runs) == "command /opt/Python.app/Contents/MacOS/Python tui.py")
        #expect(ListedProgram.line(for: ["lazygit", "./wrapper.sh"], among: Self.listed, canRun: runs) == "command lazygit ./wrapper.sh")
        #expect(ListedProgram.line(for: ["wrapper.sh", "./tui.py"], among: Self.listed, canRun: runs) == "command wrapper.sh ./tui.py")
        #expect(asked.isEmpty)
    }

    /// A script that can no longer be run, as one that was removed or lost its right
    /// to, is typed with its interpreter, as before.
    @Test func aScriptThatCanNoLongerBeRunIsTypedWithItsInterpreter() {
        #expect(ListedProgram.line(for: ["/bin/bash", "./wrapper.sh", "a b"], among: Self.listed) { _ in false } == "command /bin/bash ./wrapper.sh 'a b'")
        #expect(ListedProgram.line(for: ["/usr/bin/python3", "/opt/homebrew/bin/tui.py"], among: Self.listed) { _ in false } == "command /usr/bin/python3 /opt/homebrew/bin/tui.py")
    }

    /// Every single quote is written escaped, also one with a combining mark or a
    /// joiner after it, which is another character to Swift and the same quote to a
    /// shell. Compared by Unicode scalars, as two such texts can be equal to Swift.
    @Test func aQuoteWithACombiningMarkAfterItIsEscaped() {
        #expect(ListedProgram.word("a'\u{301}b").unicodeScalars.elementsEqual("'a'\\''\u{301}b'".unicodeScalars))
        #expect(ListedProgram.word("'\u{200D}").unicodeScalars.elementsEqual("''\\''\u{200D}'".unicodeScalars))
        #expect(ListedProgram.word("=\u{301}ls").unicodeScalars.elementsEqual("'=\u{301}ls'".unicodeScalars))
    }

    @Test func wordsAreQuotedOnlyWhereAShellWouldReadThem() {
        let plain = ["--path=/Users/me/repo", "-p", "a.b_c+d@e%f:g,h", "/tmp/x", "1", "-"]

        for word in plain {
            #expect(ListedProgram.word(word) == word)
        }

        #expect(ListedProgram.word("two words") == "'two words'")
        #expect(ListedProgram.word("it's") == #"'it'\''s'"#)
        #expect(ListedProgram.word("$HOME") == "'$HOME'")
        #expect(ListedProgram.word("*.txt") == "'*.txt'")
        #expect(ListedProgram.word("~/repo") == "'~/repo'")
        #expect(ListedProgram.word("=ls") == "'=ls'")
        #expect(ListedProgram.word("%self") == "'%self'")
        #expect(ListedProgram.word("") == "''")
        #expect(ListedProgram.word("a;b") == "'a;b'")
        #expect(ListedProgram.word("a|b&c") == "'a|b&c'")
        #expect(ListedProgram.word("{a,b}") == "'{a,b}'")
        #expect(ListedProgram.word("a#b") == "'a#b'")
        #expect(ListedProgram.word("!!") == "'!!'")
        #expect(ListedProgram.word("żółw") == "'żółw'")
    }

    /// The list is asked when the line is made: a program taken off it meanwhile
    /// does not come back.
    @Test func aProgramTakenOffTheListHasNoLine() {
        #expect(Self.line(for: ["lazygit", "--debug"], among: ["btop"]) == nil)
        #expect(Self.line(for: ["python3", "tui.py"], among: ["lazygit"]) == nil)
        #expect(Self.line(for: ["lazygit"], among: []) == nil)
    }
}
