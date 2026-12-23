//
//  SettingsPane.swift
//  Zutto
//

import Foundation

/// One tab of the settings window, as a value. A setting is in one row of one pane, which
/// a test checks against the table of settings (`ConfigSetting.all`).
nonisolated struct SettingsPane: Identifiable, Sendable {
    nonisolated enum Content: Sendable {
        /// Rows, in groups set apart by space.
        case rows([SettingsGroup])

        /// The keys of every command: `keybind`, one setting of many lines, which is
        /// never taken out as a whole.
        case shortcuts

        /// The machines of `remotes.json`.
        case machines
    }

    let title: LocalizedStringResource

    /// The system symbol over the title in the window's toolbar.
    let symbol: String

    let content: Content

    var id: String { symbol }

    init(title: LocalizedStringResource, symbol: String, content: Content) {
        self.title = title
        self.symbol = symbol
        self.content = content
    }

    init(title: LocalizedStringResource, symbol: String, groups: [SettingsGroup]) {
        self.init(title: title, symbol: symbol, content: .rows(groups))
    }

    /// The groups of a pane that has rows, else none.
    var groups: [SettingsGroup] {
        if case .rows(let groups) = content { groups } else { [] }
    }
}
