//
//  ThemeSettingTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// What a `theme` setting names, for one appearance and for both.
struct ThemeSettingTests {
    @Test func plainNameIsTheThemeForBothAppearances() {
        let theme = ThemeSetting(value: "Nord")

        #expect(theme.name(isDark: false) == "Nord")
        #expect(theme.name(isDark: true) == "Nord")
        #expect(theme.names == ["Nord"])
    }

    @Test func eachAppearanceTakesTheNameWrittenForIt() {
        let theme = ThemeSetting(value: "light:Rose Pine Dawn,dark:Rose Pine")

        #expect(theme.name(isDark: false) == "Rose Pine Dawn")
        #expect(theme.name(isDark: true) == "Rose Pine")
        #expect(theme.names == ["Rose Pine Dawn", "Rose Pine"])
    }

    @Test func orderAndSpaceAroundTheCommaDoNotCount() {
        let theme = ThemeSetting(value: "dark:Rose Pine , light:Rose Pine Dawn")

        #expect(theme.name(isDark: false) == "Rose Pine Dawn")
        #expect(theme.name(isDark: true) == "Rose Pine")
        #expect(theme.names == ["Rose Pine", "Rose Pine Dawn"])
    }

    @Test func appearanceWithoutANameOfItsOwnTakesTheValueAsItIsWritten() {
        let theme = ThemeSetting(value: "dark:Rose Pine")

        #expect(theme.name(isDark: true) == "Rose Pine")
        #expect(theme.name(isDark: false) == "dark:Rose Pine")
        #expect(theme.names == ["Rose Pine"])
    }
}
