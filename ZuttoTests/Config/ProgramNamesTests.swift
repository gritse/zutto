//
//  ProgramNamesTests.swift
//  ZuttoTests
//

import Testing
import ZuttoRelay
@testable import Zutto

/// A setting whose value is a list of program names (`ConfigValueKind.programNames`):
/// how one line of the config is read, and that the app takes the names an agent
/// keeps.
struct ProgramNamesTests {
    @Test func programNamesAreReadFromOneLine() {
        #expect(ConfigValueKind.programNames("lazygit") == ["lazygit"])
        #expect(ConfigValueKind.programNames("lazygit, btop") == ["lazygit", "btop"])
        #expect(ConfigValueKind.programNames("lazygit,btop ,  tui.py") == ["lazygit", "btop", "tui.py"])

        // A part with nothing in it and a name that was there before are passed over.
        #expect(ConfigValueKind.programNames("lazygit,, btop, lazygit,") == ["lazygit", "btop"])
        #expect(ConfigValueKind.programNames("") == [])
        #expect(ConfigValueKind.programNames(" , ") == [])

        // Names are told apart by their letters as they are.
        #expect(ConfigValueKind.programNames("Lazygit, lazygit") == ["Lazygit", "lazygit"])

        let many = (0..<33).map { "program\($0)" }

        #expect(ConfigValueKind.programNames(many.prefix(32).joined(separator: ", ")) == Array(many.prefix(32)))
        #expect(ConfigValueKind.programNames(many.joined(separator: ", ")) == nil)

        #expect(ConfigValueKind.programNames.accepts("lazygit, btop"))
        #expect(!ConfigValueKind.programNames.accepts("lazygit; btop"))
    }

    /// One part that is no name makes the whole line no value: nothing of it counts,
    /// and the line is one that cannot be read.
    @Test(arguments: [
        "/usr/bin/htop", "lazygit, ./tui.py", "lazygit btop", "lazygit; /x", "-rf", "a$b", "lazygit, claude", "..", "żółw",
        "lazygit, " + String(repeating: "n", count: 65),
    ])
    func aLineWithAPathIsNoValue(line: String) {
        #expect(ConfigValueKind.programNames(line) == nil)
        #expect(!ConfigValueKind.programNames.accepts(line))
    }

    /// The rule is written twice, as the tool compiles the config's kinds and cannot
    /// name the package: the app takes a name exactly when an agent keeps it, and as
    /// many of them.
    @Test func theAppAndTheAgentTakeTheSameNames() {
        let names = [
            "lazygit", "btop", "tui.py", "wrapper.sh", "g++", "python3.12", "a_b", "user@host", "X", "0", ".hidden", "a-b",
            String(repeating: "n", count: 64), String(repeating: "n", count: 65),
            "", "-rf", ".", "..", "/usr/bin/htop", "./lazygit", "a b", "a;b", "a$b", "a'b", "a=b", "a,b", #"a\b"#, "żółw", "a\nb", "a\tb",
            "claude", "Claude", "a%b", "a:b", "~", "*",
        ]

        for name in names where !name.contains(",") {
            #expect((ConfigValueKind.programNames(name) == [name]) == (CatalogLimits.kept(programs: [name]) == [name]), "\(name.debugDescription)")
        }

        // Every ASCII character, inside a name, at its start and alone.
        for code in UInt8(0)..<128 {
            let character = String(UnicodeScalar(code))

            for name in ["a" + character + "b", character + "ab", character] {
                #expect(ConfigValueKind.isProgramName(name) == (CatalogLimits.kept(programs: [name]) == [name]), "\(name.debugDescription)")
            }
        }

        #expect(ConfigValueKind.mostProgramNames == CatalogLimits.restoredPrograms)
        #expect(ConfigValueKind.programNameBytes == CatalogLimits.programNameBytes)

        // What the app reads of a line, an agent keeps whole.
        let line = "lazygit, btop, tui.py"

        #expect(ConfigValueKind.programNames(line).map(CatalogLimits.kept(programs:)) == ConfigValueKind.programNames(line))
    }
}
