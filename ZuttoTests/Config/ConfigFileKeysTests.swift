//
//  ConfigFileKeysTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// Putting a command on other keys in the config: which `keybind` lines go, which one
/// comes, and which stay to the byte.
struct ConfigFileKeysTests {
    private func edited(_ text: String, _ keys: String?, _ command: AppCommand) -> String? {
        ConfigFile.edited(Data(text.utf8), by: [.setKeys(keys.flatMap(KeyStroke.init(trigger:)), of: command)])
            .map { String(decoding: $0, as: UTF8.self) }
    }

    @Test(arguments: [
        // New keys, for a command on its own ones.
        ("theme = A\n", "cmd+j", AppCommand.newTab, "theme = A\nkeybind = cmd+j=new_tab\n"),
        // Again other ones: the line that counts is rewritten, and one before it goes.
        ("keybind = cmd+j=new_tab\ntheme = A\n", "cmd+shift+k", .newTab, "keybind = cmd+shift+k=new_tab\ntheme = A\n"),
        ("keybind = cmd+j=new_tab\ntheme = A\n  keybind=\"cmd+y=new_tab\"\r\n", "cmd+shift+k", .newTab, "theme = A\n  keybind=\"cmd+shift+k=new_tab\"\r\n"),
        // Its own ones back: no line is needed.
        ("keybind = cmd+j=new_tab\ntheme = A\n", "cmd+t", .newTab, "theme = A\n"),
        ("keybind = cmd+t=unbind\n", "cmd+t", .newTab, ""),
        // None: its own keys are unbound, and a command without its own needs no line.
        ("theme = A\n", nil, .newTab, "theme = A\nkeybind = cmd+t=unbind\n"),
        ("keybind = cmd+j=new_tab\n", nil, .newTab, "keybind = cmd+t=unbind\n"),
        ("keybind = cmd+j=unsplit_all\n", nil, .unsplitAll, ""),
        // Keys of another command: its line is the new one, and it is back on its own.
        ("keybind = cmd+j=new_tab\n", "cmd+j", .clearScreen, "keybind = cmd+j=clear_screen\n"),
        // Its own keys are taken by the new line alone.
        ("", "cmd+t", .clearScreen, "keybind = cmd+t=clear_screen\n"),
        // Keys that type text, by the config and by Zutto itself.
        ("keybind = cmd+j=text:x\nkeybind = cmd+y=text:y\n", "cmd+j", .newTab, "keybind = cmd+j=new_tab\nkeybind = cmd+y=text:y\n"),
        // The command's own line is the one that is kept.
        ("keybind = cmd+j=new_tab\nkeybind = cmd+y=text:y\n", "cmd+y", .newTab, "keybind = cmd+y=new_tab\n"),
        ("", "cmd+backspace", .closeTab, "keybind = cmd+backspace=close_tab\n"),
        // Other lines stay as they are, also unreadable ones about the command or the keys.
        ("keybind=\"cmd+y=new_folder\"\n# x\nkeybind = k=new_tab\nkeybind = cmd+j=no_such\n", "cmd+j", .newTab,
         "keybind=\"cmd+y=new_folder\"\n# x\nkeybind = k=new_tab\nkeybind = cmd+j=no_such\nkeybind = cmd+j=new_tab\n"),
        // Every way to write the keys and the command is known.
        ("keybind = super+Shift+J=close_tab:this\n", "cmd+w", .closeTab, ""),
        ("", "cmd+shift+=", .goToTab(3), "keybind = cmd+shift+==goto_tab:3\n"),
        ("", "ctrl++", .newSplit(.right), "keybind = ctrl++=new_split:right\n"),
    ] as [(String, String?, AppCommand, String)])
    func keysAreMoved(before: String, keys: String?, command: AppCommand, after: String) {
        let text = edited(before, keys, command)

        #expect(text == after)

        let lines = ConfigReference.linesAbove(in: text ?? before).compactMap { ConfigLine($0) }.filter { $0.key == "keybind" }.map(\.value)

        #expect(Keybindings(lines: lines)[command] == keys.flatMap(KeyStroke.init(trigger:)))
    }

    @Test(arguments: [("", "cmd+t"), ("keybind = cmd+t=unbind\n", nil), ("keybind = cmd+j=new_tab\nkeybind = cmd+t=new_tab\n", "cmd+t")] as [(String, String?)])
    func keysTheCommandHasWriteNothing(text: String, keys: String?) {
        #expect(edited(text, keys, .newTab) == nil)
    }

    @Test func nothingBelowTheReferenceCounts() {
        let below = "\(ConfigReference.marker)\nkeybind = cmd+j=new_tab\n"

        #expect(edited(below, "cmd+j", .newTab) == "keybind = cmd+j=new_tab\n\n" + below)
    }

    /// Every command goes on keys and back, and the file is as it was.
    @Test func everyCommandGoesOnOtherKeysAndBack() throws {
        for command in AppCommand.all {
            let own = Keybindings()[command]
            let moved = try #require(edited("theme = A\n", "ctrl+alt+shift+cmd+j", command))

            #expect(moved == "theme = A\nkeybind = cmd+ctrl+alt+shift+j=\(command.configName)\n")
            #expect(edited(moved, own?.configTrigger, command) == "theme = A\n", "\(command.configName)")
        }
    }
}
