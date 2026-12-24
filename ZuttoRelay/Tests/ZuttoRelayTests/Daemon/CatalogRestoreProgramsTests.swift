//
//  CatalogRestoreProgramsTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The programs that come back with their tabs, as a Zutto tells them to an agent
/// (`CatalogSettings.restorePrograms`) and as the agent keeps them
/// (`CatalogLimits.kept(programs:)`).
struct CatalogRestoreProgramsTests {
    /// The key is a list of texts. A tell that leaves it out, as one of the colors
    /// alone, leaves the list as it was, and settings never told have none.
    @Test func restoreProgramsTravelsAsAListAndMissingIsAsItWas() {
        let told = CatalogSamples.read(CatalogSettings.self, #"{"restore_programs":["lazygit","btop"],"later":1}"#)

        #expect(told == CatalogSettings(restorePrograms: ["lazygit", "btop"]))
        #expect(told?.restoredPrograms == ["lazygit", "btop"])
        #expect(CatalogSamples.line(CatalogSettings(restorePrograms: ["lazygit", "btop"])) == #"{"restore_programs":["lazygit","btop"]}"#)

        #expect(CatalogSettings().restoredPrograms == [])
        #expect(CatalogSamples.line(CatalogSettings(resumeClaude: true)) == #"{"resume_claude":true}"#)

        let kept = CatalogSettings(restorePrograms: ["lazygit"])

        #expect(kept.taking(CatalogSettings(shellIntegration: "none")) == CatalogSettings(shellIntegration: "none", restorePrograms: ["lazygit"]))
        #expect(kept.taking(CatalogSettings(colors: .sample)).restoredPrograms == ["lazygit"])
        #expect(kept.taking(CatalogSettings(restorePrograms: ["btop"])).restoredPrograms == ["btop"])

        // Anything but a list of texts is settings that cannot be read.
        #expect(CatalogSamples.read(CatalogSettings.self, #"{"restore_programs":"lazygit"}"#) == nil)
        #expect(CatalogSamples.read(CatalogSettings.self, #"{"restore_programs":[1]}"#) == nil)
    }

    /// No programs is an empty list, written out, which takes the list away.
    @Test func anEmptyListIsSaid() {
        #expect(CatalogSamples.line(CatalogSettings(restorePrograms: [])) == #"{"restore_programs":[]}"#)
        #expect(CatalogSamples.read(CatalogSettings.self, #"{"restore_programs":[]}"#) == CatalogSettings(restorePrograms: []))
        #expect(CatalogSettings(restorePrograms: ["lazygit"]).taking(CatalogSettings(restorePrograms: [])).restoredPrograms == [])
    }

    /// What the agent keeps of a list: the names of files alone, each once, in their
    /// order, 32 at most, and never Claude Code.
    @Test func programNamesAreKeptBounded() {
        for name in ["lazygit", "btop", "tui.py", "wrapper.sh", "g++", "python3.12", "a_b", "user@host", "X", String(repeating: "n", count: 64)] {
            #expect(CatalogLimits.isProgramName(name), "\(name)")
        }

        let refused = [
            "", "-rf", ".", "..", "/usr/bin/htop", "./lazygit", "a b", "a;b", "a$b", "a'b", "a=b", "a,b", #"a\b"#, "żółw", "a\nb",
            String(repeating: "n", count: 65),
        ]

        for name in refused {
            #expect(!CatalogLimits.isProgramName(name), "\(name)")
        }

        #expect(CatalogLimits.kept(programs: ["lazygit", "/bin/sh", "btop", "lazygit", "claude", "", "htop"]) == ["lazygit", "btop", "htop"])
        #expect(CatalogLimits.kept(programs: []) == [])

        let many = (0..<40).map { "program\($0)" }

        #expect(CatalogLimits.kept(programs: many) == Array(many.prefix(CatalogLimits.restoredPrograms)))
        #expect(CatalogLimits.restoredPrograms == 32)
    }
}
