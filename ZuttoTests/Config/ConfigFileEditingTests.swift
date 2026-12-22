//
//  ConfigFileEditingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// Changing settings in a config's bytes: only the lines a change is about change.
struct ConfigFileEditingTests {
    private static let marker = ConfigReference.marker

    /// The text after the changes, or `nil` when nothing is to be written.
    private func edited(_ text: String, _ edits: ConfigEdit...) -> String? {
        ConfigFile.edited(Data(text.utf8), by: edits).map { String(decoding: $0, as: UTF8.self) }
    }

    // MARK: Setting a value

    @Test(arguments: [
        ("font-size = 13\n", "font-size = 14\n"),
        ("font-size=13\n", "font-size=14\n"),
        ("  font-size   =\t13  \n", "  font-size   =\t14  \n"),
        ("font-size = \"13\"\n", "font-size = \"14\"\n"),
        ("font-size =\n", "font-size =14\n"),
        ("font-size = \n", "font-size = 14\n"),
        ("font-size = big # no comment\n", "font-size = 14\n"),
        ("font-size = 13", "font-size = 14"),
        ("# a\nfont-size = 13\n\n# b\nmine = x\n", "# a\nfont-size = 14\n\n# b\nmine = x\n"),
        // The last line counts, and the earlier ones stay.
        ("font-size = 11\ntheme = A\nfont-size = 12\n", "font-size = 11\ntheme = A\nfont-size = 14\n"),
        // A comment is no line of the key, nor is another key that begins like it.
        ("# font-size = 13\nfont-size-x = 1\n", "# font-size = 13\nfont-size-x = 1\nfont-size = 14\n"),
    ])
    func setRewritesTheValueAlone(before: String, after: String) {
        #expect(edited(before, .set(key: "font-size", value: "14")) == after)
    }

    @Test(arguments: [
        ("", "font-size = 14\n"),
        ("\n\n", "font-size = 14\n\n\n"),
        ("theme = A\n", "theme = A\nfont-size = 14\n"),
        ("theme = A", "theme = A\nfont-size = 14\n"),
        ("theme = A\n\n# the end\n", "theme = A\nfont-size = 14\n\n# the end\n"),
        ("# mine\n", "# mine\n\nfont-size = 14\n"),
        ("# mine", "# mine\n\nfont-size = 14\n"),
        ("# mine\n\n", "# mine\n\nfont-size = 14\n"),
        ("# mine\n\n\n", "# mine\n\nfont-size = 14\n\n"),
        ("\(marker)\n# x\n", "font-size = 14\n\n\(marker)\n# x\n"),
        ("theme = A\n\(marker)\n", "theme = A\nfont-size = 14\n\n\(marker)\n"),
        ("theme = A\n\n\(marker)\n", "theme = A\nfont-size = 14\n\n\(marker)\n"),
        ("# mine\n\n\(marker)\n", "# mine\n\nfont-size = 14\n\n\(marker)\n"),
        // Below the marker nothing counts and nothing changes.
        ("\(marker)\nfont-size = 13\n", "font-size = 14\n\n\(marker)\nfont-size = 13\n"),
    ])
    func setAddsALineWhereThereIsNone(before: String, after: String) {
        #expect(edited(before, .set(key: "font-size", value: "14")) == after)
    }

    @Test(arguments: ["font-size = 14\n", "font-size = \"14\"", "font-size = 3\nfont-size=14\n"])
    func setToTheValueThereWritesNothing(text: String) {
        #expect(edited(text, .set(key: "font-size", value: "14")) == nil)
    }

    @Test func valueThatWouldReadOtherwiseIsWrittenInQuotes() {
        #expect(edited("", .set(key: "theme", value: " Day ")) == "theme = \" Day \"\n")
        #expect(edited("", .set(key: "theme", value: "\"Day\"")) == "theme = \"\"Day\"\"\n")
        #expect(edited("theme = \"A\"\n", .set(key: "theme", value: "B")) == "theme = \"B\"\n")
        #expect(edited("", .set(key: "theme", value: "a \"b\"")) == "theme = a \"b\"\n")
    }

    // MARK: Line ends and bytes

    @Test func fileWithWindowsLineEndsKeepsThem() {
        #expect(edited("theme = A\r\n\r\n# b\r\n", .set(key: "theme", value: "B")) == "theme = B\r\n\r\n# b\r\n")
        #expect(edited("theme = A\r\n", .set(key: "font-size", value: "14")) == "theme = A\r\nfont-size = 14\r\n")
        #expect(edited("# a\r\n\(Self.marker)\r\n", .set(key: "font-size", value: "14"))
            == "# a\r\n\r\nfont-size = 14\r\n\r\n\(Self.marker)\r\n")
    }

    @Test func eachLineOfAFileWithMixedEndsKeepsItsOwn() {
        #expect(edited("theme = A\nfont-size = 1\r\nmine = x\r", .set(key: "font-size", value: "14"))
            == "theme = A\nfont-size = 14\r\nmine = x\r")
    }

    @Test func bytesThatAreNotUTF8Survive() {
        let odd: [UInt8] = Array("# caf".utf8) + [0xE9, 0x0A] + Array("title = ".utf8) + [0xFF, 0xC2, 0x0A]
        let below: [UInt8] = Array("\(Self.marker)\n".utf8) + [0xFE, 0x0D]
        let before = Data(odd + Array("font-size = 13\n".utf8) + below)
        let after = Data(odd + Array("font-size = 14\n".utf8) + below)

        #expect(ConfigFile.edited(before, by: [.set(key: "font-size", value: "14")]) == after)
    }

    @Test func valueWithBytesThatAreNotUTF8IsReplacedWhole() {
        let before = Data(Array("theme = A".utf8) + [0xE9] + Array("B  \n".utf8))

        #expect(ConfigFile.edited(before, by: [.set(key: "theme", value: "C")]) == Data("theme = C  \n".utf8))
    }

    @Test func byteOrderMarkStaysFirst() {
        #expect(edited("\u{FEFF}theme = A\n", .set(key: "theme", value: "B")) == "\u{FEFF}theme = B\n")
        #expect(edited("\u{FEFF}", .set(key: "theme", value: "B")) == "\u{FEFF}theme = B\n")
        #expect(edited("\u{FEFF}theme = A\n", .reset(key: "theme")) == "\u{FEFF}")
    }

    // MARK: Taking a setting out

    @Test func resetTakesOutEveryLineOfTheKeyAndNoOther() {
        #expect(edited("font-size = 1\n# a\nfont-size = big\n\ntheme = A\n\"font-size\" = 2\n", .reset(key: "font-size"))
            == "# a\n\ntheme = A\n\"font-size\" = 2\n")
        #expect(edited("theme = A\nfont-size = 1", .reset(key: "font-size")) == "theme = A\n")
        #expect(edited("font-size = 1\n\(Self.marker)\nfont-size = 2\n", .reset(key: "font-size")) == "\(Self.marker)\nfont-size = 2\n")
    }

    @Test func resetOfASettingTheFileDoesNotGiveWritesNothing() {
        #expect(edited("# font-size = 1\n", .reset(key: "font-size")) == nil)
    }

    /// The first setting of a config of comments gets its blank lines once.
    @Test(arguments: [DefaultConfig.text, "# mine\n", "# mine", "# mine\n\n", "# mine\n\(marker)\n", "", "\(marker)\n"])
    func settingAndTakingOutAgainAndAgainAddsNothing(text: String) throws {
        func roundTrip(_ text: String) throws -> String {
            let set = try #require(edited(text, .set(key: "font-size", value: "14")))

            return try #require(edited(set, .reset(key: "font-size")))
        }

        let once = try roundTrip(text)

        #expect(try roundTrip(once) == once)
        #expect(once.count <= text.count + 2)
    }

    // MARK: Colours

    @Test(arguments: ["#abcdef", "#ABCDEF", "abcdef", "\"#AbCdEf\""])
    func colourThatIsThereAlreadyIsNotSpelledAnew(value: String) {
        #expect(edited("background = \(value)\n", .set(key: "background", value: "#abcdef")) == nil)
        #expect(edited("palette = 3 = \(value.trimmingCharacters(in: ["\""]))\n", .setPaletteColor(index: 3, color: "#abcdef")) == nil)
        #expect(edited("background = \(value)\n", .set(key: "background", value: "#abcdee")) == "background = \(value.hasPrefix("\"") ? "\"#abcdee\"" : "#abcdee")\n")
    }

    // MARK: No file

    @Test func withoutAFileTheDefaultConfigIsWrittenWithTheLine() throws {
        let data = try #require(ConfigFile.edited(nil, by: [.set(key: "font-size", value: "14")]))

        #expect(String(decoding: data, as: UTF8.self) == DefaultConfig.header + "\nfont-size = 14\n\n" + ConfigReference.section)
    }

    @Test func withoutAFileAChangeOfNothingWritesNone() {
        #expect(ConfigFile.edited(nil, by: [.reset(key: "font-size"), .setFonts([]), .setPaletteColor(index: 2, color: nil)]) == nil)
    }

    // MARK: Fonts

    @Test(arguments: [
        ("", ["A"], "font-family = A\n"),
        ("", ["A", "B"], "font-family = A\nfont-family = B\n"),
        ("font-family = A\ntheme = T\n", ["A", "B", "C"], "font-family = A\nfont-family = B\nfont-family = C\ntheme = T\n"),
        ("font-family = A\n# b\nfont-family = \"B\"\nfont-family = C\n", ["B", "C"], "# b\nfont-family = \"B\"\nfont-family = C\n"),
        ("font-family = A\n# b\nfont-family = \"B\"\n", ["B", "A"], "font-family = B\n# b\nfont-family = \"A\"\n"),
        ("font-family = A\nfont-family = B\nfont-family = C\n", ["D"], "font-family = D\n"),
        ("font-family = A\nfont-family = A\n", ["A"], "font-family = A\n"),
        ("theme = T\nfont-family = A\nfont-family = B\n", [], "theme = T\n"),
        // The list that an empty value starts anew is the one that counts.
        ("font-family = A\nfont-family =\nfont-family = B\n", ["C"], "font-family = A\nfont-family =\nfont-family = C\n"),
        ("font-family =\n", ["C"], "font-family =\nfont-family = C\n"),
        // One empty name is no font, a theme's neither.
        ("theme = T\n", [""], "theme = T\nfont-family =\n"),
        ("font-family =\nfont-family = B\n", [""], "font-family =\n"),
        ("font-family = A\nfont-family = B\n", [""], "font-family =\n"),
    ] as [(String, [String], String)])
    func fontsAreWrittenInOrder(before: String, fonts: [String], after: String) {
        #expect(edited(before, .setFonts(fonts)) == after)
    }

    @Test func fontsThatAreThereWriteNothing() {
        #expect(edited("font-family = A\nfont-family = \"B\"\n", .setFonts(["A", "B"])) == nil)
        #expect(edited("theme = T\n", .setFonts([])) == nil)
    }

    // MARK: The palette

    @Test func paletteEntryIsRewrittenWhereItCounts() {
        let text = "palette = 3=#111111\npalette = 4=#444444\npalette = 3 = #222222\npalette = 3=red\npalette = 13=#333333\n"

        #expect(edited(text, .setPaletteColor(index: 3, color: "#abcdef"))
            == "palette = 3=#111111\npalette = 4=#444444\npalette = 3=#abcdef\npalette = 3=red\npalette = 13=#333333\n")
        #expect(edited(text, .setPaletteColor(index: 3, color: nil))
            == "palette = 4=#444444\npalette = 3=red\npalette = 13=#333333\n")
        #expect(edited(text, .setPaletteColor(index: 9, color: "#abcdef")) == text + "palette = 9=#abcdef\n")
        #expect(edited(text, .setPaletteColor(index: 4, color: "#444444")) == nil)
        #expect(edited(text, .setPaletteColor(index: 5, color: nil)) == nil)
    }

    @Test func newPaletteEntryFollowsTheOthers() {
        #expect(edited("palette = 3=#111111\ntheme = A\n", .setPaletteColor(index: 9, color: "#abcdef"))
            == "palette = 3=#111111\npalette = 9=#abcdef\ntheme = A\n")
        #expect(edited("theme = A\n", .setPaletteColor(index: 9, color: "#abcdef")) == "theme = A\npalette = 9=#abcdef\n")
    }

    // MARK: Several changes

    @Test func changesAreMadeInOrder() {
        #expect(edited("theme = A\n", .set(key: "window-width", value: "80"), .reset(key: "theme"), .set(key: "window-width", value: "90"))
            == "window-width = 90\n")
        #expect(edited("theme = A\n", .set(key: "theme", value: "B"), .set(key: "theme", value: "A")) == nil)
    }

    // MARK: Whatever the file

    /// The lines the made-up files are of. Each has a key of the table, or is none.
    private static let lines = [
        "", "  ", "# comment", "no equals sign", "unknown = x", "= x", "font-size = 12", "font-size=\"15\"", " font-size = big ",
        "theme = A", "font-family = A", "font-family = \"B\"", "font-family =", "palette = 3=#333333", "palette = 3 = #fff",
        "palette = 4=#444", "palette = 3=red", "keybind = cmd+k=new_tab", "keybind = cmd+==text:=",
        "keybind = \"cmd+t=clear_screen\"", "keybind = cmd+t=unbind", "keybind = cmd+j=text:x", "keybind = k=new_tab", "keybind = cmd+j=new_tab", "café = é", "\u{A0}theme\u{A0}=\u{A0}B\u{A0}",
        "font-size =\u{338} 3",
    ]

    private static let edits: [ConfigEdit] = [
        .set(key: "font-size", value: "14"), .set(key: "theme", value: "C"), .set(key: "theme", value: " \"D\" "),
        .reset(key: "font-size"), .reset(key: "theme"), .reset(key: "background"), .setFonts([]), .setFonts(["A"]), .setFonts(["B", "A", "C"]),
        .setPaletteColor(index: 3, color: "#abcdef"), .setPaletteColor(index: 4, color: nil), .setPaletteColor(index: 7, color: "#777777"),
        .setKeys(nil, of: .newTab), .setKeys(KeyStroke(trigger: "cmd+t"), of: .newTab), .setKeys(KeyStroke(trigger: "cmd+j"), of: .newTab),
        .setKeys(KeyStroke(trigger: "cmd+t"), of: .clearScreen), .setKeys(nil, of: .unsplitAll),
    ]

    private static func key(of edit: ConfigEdit) -> String {
        switch edit {
        case .set(let key, _), .reset(let key): key
        case .setFonts: "font-family"
        case .setPaletteColor: "palette"
        case .setKeys: "keybind"
        }
    }

    /// Every line of another key, comment and odd line is there as it was, in its order,
    /// with its end; the reference is the same to the byte; the change reads as asked; and
    /// making it again changes nothing.
    @Test func whateverTheFileOnlyTheSettingChanges() throws {
        var generator = Seeded(state: 4)

        for _ in 0..<1500 {
            // Not `\r` among the others: with a blank line that ends in `\n` after it, the
            // two are one end.
            let ends = Int.random(in: 0..<4, using: &generator) == 0 ? ["\r"] : ["\n", "\r\n"]
            var text = Bool.random(using: &generator) ? "\u{FEFF}" : ""

            for _ in 0..<Int.random(in: 0...9, using: &generator) {
                text += try #require(Self.lines.randomElement(using: &generator)) + #require(ends.randomElement(using: &generator))
            }

            if Bool.random(using: &generator) {
                text += "\(Self.marker)\nfont-size = 99\n"
            } else if Bool.random(using: &generator) {
                text += "font-size = 11"
            }

            let edit = try #require(Self.edits.randomElement(using: &generator))
            let key = Self.key(of: edit)
            let before = ConfigFileLines(Data(text.utf8))
            let data = ConfigFile.edited(before.data, by: [edit]) ?? before.data
            let after = ConfigFileLines(data)

            func others(_ file: ConfigFileLines, withBlank: Bool) -> [ConfigFileLines.Line] {
                file.lines.filter { $0.setting?.key != key && (withBlank || !$0.content.isEmpty) }
            }

            func values(_ file: ConfigFileLines) -> [String] {
                file.lines.compactMap(\.setting).filter { $0.key == key }.map(\.value)
            }

            // Blank lines come only with the first line of a setting, two at most.
            let isNew = values(before).isEmpty
            let blankLines = others(after, withBlank: true).count - others(before, withBlank: true).count

            #expect((0...(isNew ? 2 : 0)).contains(blankLines), "\(text.debugDescription) \(edit)")

            var kept = others(before, withBlank: !isNew)

            // A last line without an end gets one when a line follows it.
            if let last = kept.last, last.end.isEmpty, let now = others(after, withBlank: !isNew).last, now.content == last.content {
                kept[kept.count - 1].end = now.end
            }

            #expect(others(after, withBlank: !isNew) == kept, "\(text.debugDescription) \(edit)")
            #expect(after.reference == before.reference)
            #expect(text.hasPrefix("\u{FEFF}") == String(decoding: data, as: UTF8.self).hasPrefix("\u{FEFF}"))
            #expect(ConfigFile.edited(data, by: [edit]) == nil, "\(text.debugDescription) \(edit)")

            switch edit {
            case .set(_, let value):
                #expect(values(after).last == value)
                #expect(values(after).dropLast() == values(before).dropLast())

            case .reset:
                #expect(values(after).isEmpty)

            case .setFonts(let names):
                #expect(Array(values(after).split(separator: "", omittingEmptySubsequences: false).last ?? []) == names)

            case .setKeys(let stroke, let command):
                func isAboutIt(_ line: String) -> Bool {
                    guard let binding = Keybindings.binding(of: line) else {
                        return false
                    }

                    return binding.action == .command(command) || binding.stroke == stroke || binding.action == .unbind
                }

                #expect(Keybindings(lines: values(after))[command] == stroke, "\(text.debugDescription) \(edit)")
                #expect(values(after).filter { !isAboutIt($0) } == values(before).filter { !isAboutIt($0) }, "\(text.debugDescription) \(edit)")

            case .setPaletteColor(let index, let color):
                let entries = values(after).compactMap(ConfigValueKind.paletteEntry)

                #expect(entries.last { $0.index == index }?.color == color)
                #expect(values(after).filter { ConfigValueKind.paletteEntry($0)?.index != index }
                    == values(before).filter { ConfigValueKind.paletteEntry($0)?.index != index })
            }
        }
    }
}
