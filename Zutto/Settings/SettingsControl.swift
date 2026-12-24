//
//  SettingsControl.swift
//  Zutto
//

import Foundation

/// How a setting is changed in the settings window. Those that are the same for several
/// settings carry what differs; the others are controls of one setting.
nonisolated enum SettingsControl: Sendable {
    /// A box to tick, with its words. The setting is written as one of the two values.
    case toggle(LocalizedStringResource, on: String = "true", off: String = "false")

    /// A menu of the values a setting takes, each with its words.
    case choice([SettingsOption])

    /// A field for a number, with a stepper beside it that goes by ones.
    case number(in: ClosedRange<Double>, unit: LocalizedStringResource)

    /// A slider for a share, shown in percent.
    case share(in: ClosedRange<Double>)

    /// A well for a colour.
    case color

    /// The theme, or the two of them.
    case theme

    /// The font, one of those the Mac has or the one that comes with Zutto.
    case font

    /// A well for each of the 16 ANSI colours.
    case palette

    /// A sound for a reason, or for all of them with `nil`.
    case sound(Attention?)

    /// The window's size in columns and rows.
    case windowSize

    /// How far the trackpad and the mouse wheel scroll.
    case scrollSpeeds

    /// The list of the programs that come back with their tabs.
    case programs

    /// The button that opens the config file.
    case editConfigFile
}
