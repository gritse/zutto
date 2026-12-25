//
//  ProgramEntryTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// What a text typed into the field that adds programs gives (`ProgramEntry`): the
/// names it adds, or why it adds none.
struct ProgramEntryTests {
    private static let listed = ["lazygit", "btop"]

    private func entry(_ text: String, listed: [String] = listed) -> ProgramEntry {
        ProgramEntry(text: text, listed: listed)
    }

    @Test func aNameIsAdded() {
        #expect(entry("htop").names == ["htop"])
        #expect(entry("htop").problem == nil)
        #expect(entry("htop").canAdd)
        #expect(entry(" tui.py ").names == ["tui.py"])
    }

    /// Nothing typed adds nothing, and needs no words.
    @Test func nothingTypedAddsNothingAndSaysNothing() {
        for text in ["", "  ", ",", " , "] {
            #expect(entry(text).names.isEmpty, "\(text.debugDescription)")
            #expect(entry(text).problem == nil, "\(text.debugDescription)")
            #expect(!entry(text).canAdd, "\(text.debugDescription)")
        }
    }

    @Test(arguments: ["/usr/bin/htop", "./htop", "bin/htop", ".", "..", "htop /usr/bin/ncdu"])
    func aNameWithItsFolderIsRefused(text: String) {
        #expect(entry(text).problem == .folder)
        #expect(!entry(text).canAdd)
    }

    @Test(arguments: ["a;b", "a$b", "żółw", "a'b", "a=b", "htop a*"])
    func aNameWithOtherCharactersIsRefused(text: String) {
        #expect(entry(text).problem == .characters)
        #expect(entry(text).names.isEmpty)
    }

    @Test func aNameThatBeginsWithADashIsRefused() {
        #expect(entry("-rf").problem == .leadingDash)
        #expect(entry("htop --debug").problem == .leadingDash)
    }

    @Test func aNameThatIsTooLongIsRefused() {
        #expect(entry(String(repeating: "n", count: 64)).canAdd)
        #expect(entry(String(repeating: "n", count: 65)).problem == .tooLong)
    }

    @Test func claudeCodeIsRefused() {
        #expect(entry("claude").problem == .claudeCode)
        #expect(entry("htop, claude").problem == .claudeCode)

        // Names are told apart by their letters as they are.
        #expect(entry("Claude").names == ["Claude"])
    }

    /// A name that is listed adds nothing; among others it is passed over.
    @Test func aNameThatIsListedAlreadyIsRefused() {
        #expect(entry("lazygit").problem == .listedAlready)
        #expect(entry("lazygit, btop").problem == .listedAlready)
        #expect(entry("lazygit htop").names == ["htop"])
        #expect(entry("Lazygit").names == ["Lazygit"])
    }

    @Test func aNameTooManyIsRefused() {
        let full = (0..<32).map { "program\($0)" }

        #expect(entry("htop", listed: full).problem == .tooMany)
        #expect(entry("htop", listed: Array(full.dropLast())).names == ["htop"])
        #expect(entry("htop ncdu", listed: Array(full.dropLast())).problem == .tooMany)
        #expect(entry("program0", listed: full).problem == .listedAlready)
    }

    /// Several names at once, with commas or blanks between them, as pasted from a
    /// config: each is added once, in the order typed.
    @Test func pastedNamesAreAllAdded() {
        #expect(entry("htop, ncdu  k9s").names == ["htop", "ncdu", "k9s"])
        #expect(entry("htop,ncdu,htop\ttig\n").names == ["htop", "ncdu", "tig"])
    }

    /// What is added is what the config takes as a line.
    @Test func whatIsAddedIsWhatTheConfigTakes() {
        let names = Self.listed + entry("htop, ncdu  k9s tui.py g++ user@host").names

        #expect(ConfigValueKind.programNames(names.joined(separator: ", ")) == names)
    }

    /// Each problem has words of its own, in one short line.
    @Test func everyProblemHasItsWords() {
        let problems: [ProgramEntry.Problem] = [.folder, .leadingDash, .characters, .tooLong, .claudeCode, .listedAlready, .tooMany]
        let texts = problems.map { String(localized: $0.text) }

        #expect(Set(texts).count == problems.count)
        #expect(texts.allSatisfy { !$0.isEmpty && $0.count <= 44 })
    }

    /// What is added to a list is never a name it has, nor one twice, whoever asks.
    @Test func noNameIsAddedTwice() {
        #expect(ProgramEntry.added(["btop", "lazygit", "htop", "btop"], to: ["lazygit"]) == ["btop", "htop"])
        #expect(ProgramEntry.added(["lazygit"], to: ["lazygit"]).isEmpty)
        #expect(ProgramEntry.added([], to: ["lazygit"]).isEmpty)
        #expect(ProgramEntry.added(["Lazygit"], to: ["lazygit"]) == ["Lazygit"])
    }

    /// Removing a name selects the one that took its place, or else the last.
    @Test func theNeighbourIsSelectedAfterARemoval() {
        let names = ["lazygit", "btop", "htop"]

        #expect(ProgramEntry.list(names, without: "btop").names == ["lazygit", "htop"])
        #expect(ProgramEntry.list(names, without: "btop").selection == "htop")
        #expect(ProgramEntry.list(names, without: "htop").selection == "btop")
        #expect(ProgramEntry.list(["lazygit"], without: "lazygit").names.isEmpty)
        #expect(ProgramEntry.list(["lazygit"], without: "lazygit").selection == nil)
        #expect(ProgramEntry.list(names, without: "k9s").names == names)
    }
}
