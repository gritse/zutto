//
//  SettingsPane.swift
//  Zutto
//

import Foundation

/// One tab of the settings window, as a value: its rows, in groups set apart by space.
/// Every setting Zutto has is in one row of one pane, which a test checks against the
/// table of settings (`ConfigSetting.all`).
nonisolated struct SettingsPane: Identifiable, Sendable {
    let title: LocalizedStringResource

    /// The system symbol over the title in the window's toolbar.
    let symbol: String

    let groups: [SettingsGroup]

    var id: String { symbol }
}
