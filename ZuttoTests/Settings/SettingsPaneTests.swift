//
//  SettingsPaneTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The panes of the settings window against the table of settings.
struct SettingsPaneTests {
    private static let rows = SettingsPane.all.flatMap(\.groups).flatMap(\.rows)

    @Test func everySettingInAPaneIsOneZuttoHasAndIsThereOnce() {
        let keys = Self.rows.flatMap(\.keys)

        #expect(keys.allSatisfy { ConfigSetting.named($0) != nil })
        #expect(Set(keys).count == keys.count)
    }

    /// Settings that are in no row: the keys have a pane of their own, and a theme is only
    /// chosen in the config for now, as many of them do not look right yet.
    private static let withoutARow = ["keybind", "theme"]

    /// A new setting gets a row.
    @Test func everySettingHasARow() {
        #expect(Set(ConfigSetting.all.map(\.key)) == Set(Self.rows.flatMap(\.keys) + Self.withoutARow))
    }

    @Test func rowsOfColoursAreSettingsThatTakeOne() throws {
        for row in Self.rows {
            if case .color = row.control {
                #expect(try #require(ConfigSetting.named(row.id)).kind == .color, "\(row.id)")
            }
        }
    }

    /// `ForEach` tells the rows of a pane and its groups apart by them.
    @Test func rowsAndGroupsHaveIDsOfTheirOwn() {
        for pane in SettingsPane.all {
            #expect(Set(pane.groups.map(\.id)).count == pane.groups.count)
            #expect(Set(pane.groups.flatMap(\.rows).map(\.id)).count == pane.groups.flatMap(\.rows).count)
        }

        #expect(Set(SettingsPane.all.map(\.id)).count == SettingsPane.all.count)
    }

    @Test func controlsWriteWhatTheirSettingsTake() throws {
        for row in Self.rows {
            switch row.control {
            case .toggle(_, let on, let off):
                let setting = try #require(ConfigSetting.named(row.id))

                #expect(setting.accepts(on) && setting.accepts(off) && on != off, "\(row.id)")
                #expect([on, off].contains(setting.defaultValue), "\(row.id)")

            case .choice(let options):
                let setting = try #require(ConfigSetting.named(row.id))

                guard case .choice(let words) = setting.kind else {
                    Issue.record("\(row.id) is no choice")

                    continue
                }

                #expect(Set(options.map(\.value)) == Set(words), "\(row.id)")
                #expect(words.contains(setting.defaultValue), "\(row.id)")

            case .number(let range, _), .share(let range):
                let setting = try #require(ConfigSetting.named(row.id))

                #expect(setting.accepts(ConfigNumber.text(range.lowerBound)), "\(row.id)")
                #expect(Double(setting.defaultValue).map(range.contains) == true, "\(row.id)")

            case .color, .fonts, .palette, .sound, .windowSize, .scrollSpeeds, .editConfigFile:
                break
            }
        }
    }
}
