//
//  ThemeChoiceTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The `theme` setting as the settings window reads and writes it.
struct ThemeChoiceTests {
    @Test func oneThemeIsForBothAppearances() {
        let choice = ThemeChoice("Nord")

        #expect(!choice.followsAppearance)
        #expect(choice.light == "Nord" && choice.dark == "Nord")
        #expect(choice.value(isDark: false) == "Nord")
    }

    @Test func twoThemesAreReadApart() {
        let choice = ThemeChoice("light:Day, dark:Night")

        #expect(choice.followsAppearance)
        #expect(choice.light == "Day" && choice.dark == "Night")
        #expect(choice.value(isDark: false) == "light:Day,dark:Night")
    }

    @Test func themeForOneAppearanceAloneStaysSo() {
        var choice = ThemeChoice("dark:Night")

        #expect(choice.light == nil && choice.dark == "Night")
        #expect(choice.value(isDark: false) == "dark:Night")

        choice.light = "Day"

        #expect(choice.value(isDark: false) == "light:Day,dark:Night")
    }

    @Test func noThemeWritesNothing() {
        #expect(ThemeChoice(nil).both == nil)
        #expect(ThemeChoice(nil).value(isDark: true) == nil)
    }

    @Test func choosingApartBeginsWithTheOneThereIs() {
        var choice = ThemeChoice("Nord")

        choice.followsAppearance = true

        #expect(choice.value(isDark: false) == "light:Nord,dark:Nord")
    }

    @Test(arguments: [(false, "Day"), (true, "Night")])
    func themeInUseStaysForBoth(isDark: Bool, name: String) {
        var choice = ThemeChoice("light:Day,dark:Night")

        choice.followsAppearance = false

        #expect(choice.value(isDark: isDark) == name)
    }
}
