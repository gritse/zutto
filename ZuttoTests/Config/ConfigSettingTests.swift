//
//  ConfigSettingTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto

/// The table of settings says what the code does: the defaults the reference names are
/// the ones Zutto uses, and the colours it takes are the ones it can read.
@MainActor
struct ConfigSettingTests {
    /// How the code reads each setting whose default the reference writes as a value.
    /// A setting missing here, with such a default, fails the test.
    private static let readings: [String: (Config) -> String] = [
        "window-save-state": { "\($0.savesWindowState)" },
        "shell-integration": { $0.shellIntegration },
        "window-width": { "\($0.windowGrid as Any)" },
        "window-height": { "\($0.windowGrid as Any)" },
        "window-show-tab-bar": { "\($0.tabBarVisibility)" },
        "macos-titlebar-style": { "\($0.titlebarStyle)" },
        "window-title": { "\($0.windowTitle)" },
        "workspace-title": { "\($0.workspaceTitle)" },
        "mouse-scroll-multiplier": { "\($0.scrollMultiplier)" },
        "attention-sound": { "\([Attention.needsInput, .finished, .failed].map($0.attentionSound(for:)))" },
        "attention-sound-needs-input": { "\($0.attentionSound(for: .needsInput) as Any)" },
        "attention-sound-finished": { "\($0.attentionSound(for: .finished) as Any)" },
        "attention-sound-failed": { "\($0.attentionSound(for: .failed) as Any)" },
        "font-size": { "\($0.font.pointSize)" },
        "window-padding-x": { "\($0.paddingX)" },
        "window-padding-y": { "\($0.paddingY)" },
        "macos-option-as-alt": { "\($0.optionAsAltKeys)" },
        "clipboard-read": { "\($0.clipboardRead)" },
        "clipboard-write": { "\($0.clipboardWrite)" },
        "auto-update": { "\($0.updateSettings.checksAutomatically)" },
        "auto-update-channel": { "\($0.updateSettings.channel)" },
        "unfocused-split-opacity": { "\($0.unfocusedSplitOpacity)" },
    ]

    @Test func defaultTheReferenceNamesIsTheOneZuttoUses() {
        for setting in ConfigSetting.all where setting.kind != .bool && !setting.repeats && setting.accepts(setting.defaultValue) {
            // A text such as a theme's name has no value for "none" to compare with.
            if case .text = setting.kind, !setting.key.hasPrefix("attention-sound") {
                continue
            }

            guard let reading = Self.readings[setting.key] else {
                Issue.record("\(setting.key) has no reading in the test")

                continue
            }

            #expect(reading(Config()) == reading(Config(values: [setting.key: [setting.defaultValue]])), "\(setting.key)")
        }
    }

    @Test func switchesDefaultToTrueOrFalseAndZuttoUsesIt() {
        for setting in ConfigSetting.all where setting.kind == .bool {
            #expect(["true", "false"].contains(setting.defaultValue), "\(setting.key)")
            #expect(Config().bool(setting.key) == (setting.defaultValue == "true"), "\(setting.key)")
        }
    }

    @Test(arguments: [
        "#abc", "abc", "#a1b2c3", "a1b2c3", "#123456789", "#123456789abc", "123456789abc",
        "#abcd", "#12345", "#1234567", "#12345g", "#", "", "black", "rgb:1/2/3", " #abc ", "#ＡＢＣ",
    ])
    func colourIsTakenExactlyWhenItCanBeRead(text: String) {
        let accepted = ConfigValueKind.color.accepts(text)

        #expect(accepted == (Config.parseColor(text) != nil))

        if text.hasPrefix("#"), text.trimmingCharacters(in: .whitespaces) == text {
            #expect(accepted == (Color.parse(text) != nil && text.allSatisfy(\.isASCII)))
        }
    }

    @Test func paletteEntryTakesTheSameColours() {
        #expect(ConfigValueKind.paletteEntry.accepts("1=#abc"))
        #expect(ConfigValueKind.paletteEntry.accepts("15=123456789abc"))
        #expect(!ConfigValueKind.paletteEntry.accepts("16=#abc"))
        #expect(!ConfigValueKind.paletteEntry.accepts("1=red"))
    }

    @Test func paletteLinesThatCannotBeReadAreNamedAndLeftOut() {
        let config = Config(values: ["palette": ["1=#cc6666", "200=#ffffff", "2=red"]])

        #expect(config.unreadableSettings == ["palette = 200=#ffffff", "palette = 2=red"])
        #expect(config.strings("palette") == ["1=#cc6666"])
    }
}
