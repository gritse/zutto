//
//  ConfigLineTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// One line of a config file in Ghostty's `key = value` format.
struct ConfigLineTests {
    @Test func lineSetsAKeyToAValue() {
        let line = ConfigLine("font-size = 14")

        #expect(line?.key == "font-size")
        #expect(line?.value == "14")
    }

    @Test(arguments: ["font-size=14", "  font-size   =   14  ", "\tfont-size = 14"])
    func spaceAroundTheKeyAndTheValueDoesNotCount(line: String) {
        #expect(ConfigLine(line) == ConfigLine("font-size = 14"))
    }

    @Test func valueLosesTheQuotesItIsWrittenIn() {
        #expect(ConfigLine("theme = \"Xcode Dark hc\"")?.value == "Xcode Dark hc")
    }

    @Test func valueKeepsWhatComesAfterItsFirstEqualsSign() {
        let line = ConfigLine("keybind = cmd+t=new_tab")

        #expect(line?.key == "keybind")
        #expect(line?.value == "cmd+t=new_tab")
    }

    @Test func keyMayBeSetToNothing() {
        let line = ConfigLine("font-family =")

        #expect(line?.key == "font-family")
        #expect(line?.value == "")
    }

    @Test(arguments: ["", "   ", "# a comment", "  # font-size = 14", "no equals sign"])
    func lineThatSetsNothingIsNoLine(line: String) {
        #expect(ConfigLine(line) == nil)
    }

    @Test func partOfALongerTextIsReadLikeALineOfItsOwn() {
        let text = "font-size = 14\ntheme = Nord"
        let lines = text.split(whereSeparator: \.isNewline).compactMap { ConfigLine($0) }

        #expect(lines.map(\.key) == ["font-size", "theme"])
        #expect(lines.map(\.value) == ["14", "Nord"])
    }
}
