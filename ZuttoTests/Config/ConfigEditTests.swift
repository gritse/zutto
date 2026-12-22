//
//  ConfigEditTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Which changes of the config may be written at all.
struct ConfigEditTests {
    @Test(arguments: [
        ConfigEdit.set(key: "font-size", value: "14"),
        .set(key: "theme", value: "light:Day,dark:Night"),
        .set(key: "background", value: "#102030"),
        .reset(key: "font-size"),
        .setKeys(nil, of: .newTab),
        .setKeys(KeyStroke(.character("k"), modifiers: [.command, .shift]), of: .newTab),
        .setFonts([]),
        .setFonts(["Menlo", "Ärial"]),
        .setPaletteColor(index: 0, color: "#fff"),
        .setPaletteColor(index: 15, color: nil),
    ])
    func changeZuttoCanReadIsValid(edit: ConfigEdit) {
        #expect(edit.isValid)
    }

    @Test(arguments: [
        ConfigEdit.set(key: "no-such-setting", value: "1"),
        .set(key: "font-size", value: "big"),
        .set(key: "font-size", value: ""),
        .set(key: "theme", value: "Day\nfont-size = 3"),
        .set(key: "theme", value: "Day\u{2028}"),
        .set(key: "theme", value: "Day\u{85}"),
        .set(key: "theme", value: "Day\u{1B}[31m"),
        .set(key: "font-family", value: "Menlo"),
        .set(key: "keybind", value: "cmd+k=new_tab"),
        .set(key: "palette", value: "0=#fff"),
        .reset(key: "no-such-setting"),
        .reset(key: "keybind"),
        .setKeys(KeyStroke(.character("k"), modifiers: .shift), of: .newTab),
        .setKeys(KeyStroke(.character("K"), modifiers: .command), of: .newTab),
        .setKeys(KeyStroke(.character("\u{A0}"), modifiers: .option), of: .newTab),
        .setFonts(["Menlo", ""]),
        .setFonts(["Menlo\r"]),
        .setFonts(["Menlo", "\u{301}Mono "]),
        .set(key: "theme", value: "\u{301}Day"),
        .setPaletteColor(index: 16, color: "#fff"),
        .setPaletteColor(index: -1, color: nil),
        .setPaletteColor(index: 3, color: "red"),
    ])
    func changeZuttoCouldNotReadIsNotValid(edit: ConfigEdit) {
        #expect(!edit.isValid)
        #expect(ConfigFile.edited(nil, by: [edit]) == nil)
    }
}
