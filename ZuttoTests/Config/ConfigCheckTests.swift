//
//  ConfigCheckTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// What `zutto config check` finds in a config, line by line, and that it finds what
/// the loader ignores.
struct ConfigCheckTests {
    private static let themes: Set = ["Dracula", "Xcode Dark", "Xcode Light"]

    private static func problems(_ text: String) -> [String] {
        ConfigCheck.problems(in: text, isTheme: themes.contains).map(\.description)
    }

    @Test func cleanConfigHasNoProblems() {
        let text = """
            # A comment
            font-size = 14

            theme = light:Xcode Light,dark:Xcode Dark
            keybind = cmd+shift+t=new_tab
            keybind = cmd+e=text:a=b
            palette = 1=#ff0000
            font-family =
            """

        #expect(Self.problems(text).isEmpty)
        #expect(ConfigCheck.settingCount(in: text) == 6)
    }

    @Test func emptyFileHasNoProblems() {
        #expect(Self.problems("").isEmpty)
        #expect(ConfigCheck.settingCount(in: "") == 0)
    }

    @Test func unknownKeyIsNamedWithItsLine() {
        #expect(Self.problems("font-size = 12\nfont-sise = 12") == ["line 2: font-sise: no such setting"])
    }

    @Test(arguments: [
        ("font-thicken = flase", "font-thicken = flase: takes true | false"),
        ("window-save-state = sometimes", "window-save-state = sometimes: takes always | default | never"),
        ("font-size = abc", "font-size = abc: takes a number, 1 or more"),
        ("window-width = 1.5", "window-width = 1.5: takes a whole number, 0 or more"),
        ("background = #12", "background = #12: takes #rgb, #rrggbb, #rrrgggbbb or #rrrrggggbbbb, the # optional"),
        ("palette = 16=#ffffff", "palette = 16=#ffffff: takes N=COLOR, N from 0 to 15"),
        ("keybind = cmd+t=no_such_thing", "keybind = cmd+t=no_such_thing: takes keys=action, as cmd+shift+t=new_tab"),
        ("mouse-scroll-multiplier = fast", "mouse-scroll-multiplier = fast: takes a number, or precision:N,discrete:N"),
    ])
    func valueOfEachKindThatCannotBeReadIsNamed(line: String, problem: String) {
        #expect(Self.problems(line) == ["line 1: " + problem])
    }

    @Test func missingThemeIsNamed() {
        #expect(Self.problems("theme = Foo") == ["line 1: theme = Foo: no such theme: Foo"])
        #expect(Self.problems("theme = light:Xcode Light,dark:Nope") == ["line 1: theme = light:Xcode Light,dark:Nope: no such theme: Nope"])
    }

    @Test func lineWithoutEqualsSignIsNamed() {
        #expect(Self.problems("font-size 12\n= 3") == ["line 1: not key = value", "line 2: not key = value"])
    }

    @Test func linesBelowTheMarkerAreIgnored() {
        let text = "font-size = 14\n" + ConfigReference.marker + "\nfont-sise = 12\nfont-size = abc\n"

        #expect(Self.problems(text).isEmpty)
        #expect(ConfigCheck.settingCount(in: text) == 1)
    }

    @Test func windowsLineEndsCountLinesAlike() {
        #expect(Self.problems("font-size = 14\r\n\r\nfont-sise = 1\r\n") == ["line 3: font-sise: no such setting"])
    }

    /// The check names what the loader ignores, and nothing else: the same tests.
    @Test(arguments: [
        "font-size = abc\nfont-sise = 12\nwindow-title = tab",
        "keybind = cmd+t=nothing\nclipboard-read = maybe\ntheme = Dracula",
        "palette = 3=#123\npalette = 99=#123\nmacos-option-as-alt = both\nbackground-sessions = 1",
        "font-family = Menlo\nwhat = ever\nwindow-padding-x = -1",
    ])
    func checkFindsWhatTheLoaderIgnores(text: String) {
        var values: [String: [String]] = [:]

        for line in ConfigReference.linesAbove(in: text).compactMap(ConfigLine.init) {
            values[line.key, default: []].append(line.value)
        }

        let config = Config(values: values)
        let ignored = config.unreadableSettings + config.unknownKeys + config.keybindings.unreadable.map { "keybind = \($0)" }

        let found = ConfigCheck.problems(in: text, isTheme: Self.themes.contains).map { problem in
            problem.text.components(separatedBy: ": ").first ?? problem.text
        }

        #expect(Set(found) == Set(ignored))
    }

    // MARK: The reference without comment marks

    @Test func plainReferenceListsEveryKeyOnce() {
        let plain = ConfigReference.plain(ConfigSetting.all)
        let lines = plain.split(separator: "\n")

        for setting in ConfigSetting.all {
            #expect(lines.count { $0.hasPrefix("\(setting.key) = ") } == 1, "\(setting.key)")
        }

        #expect(!lines.contains { $0.hasPrefix("#") })
    }

    @Test func plainReferenceOfOneKey() throws {
        let setting = try #require(ConfigSetting.named("font-size"))
        let plain = ConfigReference.plain([setting])

        #expect(plain.hasPrefix("font-size = a number, 1 or more (default: 13)\n    The size"))
        #expect(!plain.contains("theme"))
    }

    // MARK: What the check repeats

    @Test func controlCharactersAreTakenOutAndLongTextCut() {
        let long = String(repeating: "x", count: 200)
        let found = Self.problems("font-size = \u{1B}]52;c;?\u{07}abc\n\u{1B}[31mkey = 1\n" + long + " = 1")

        #expect(found[0] == "line 1: font-size = ]52;c;?abc: takes a number, 1 or more")
        #expect(found[1] == "line 2: [31mkey: no such setting")
        #expect(found[2] == "line 3: " + String(repeating: "x", count: ConfigCheck.shownLength) + "…: no such setting")
        #expect(!found.joined().unicodeScalars.contains { $0.value < 0x20 })
    }

    @Test func bytesThatAreNotUTF8AreNamedAboveTheMarkerAndIgnoredBelowIt() {
        var data = Data("font-size = 14\nfont-family = M".utf8) + Data([0xFF, 0xFE]) + Data("\n".utf8)

        data += Data((ConfigReference.marker + "\n").utf8) + Data([0xC3, 0x28, 0x0A])

        #expect(ConfigCheck.problems(in: ConfigText.decode(data), isTheme: Self.themes.contains).map(\.description) == ["line 2: not UTF-8 text"])

        let clean = Data("\u{FEFF}font-size = 14\n".utf8) + Data((ConfigReference.marker + "\n").utf8) + Data([0xFF])

        #expect(Self.problems(ConfigText.decode(clean)).isEmpty)
    }
}
