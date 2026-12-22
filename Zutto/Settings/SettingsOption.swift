//
//  SettingsOption.swift
//  Zutto
//

import Foundation

/// One value a menu of the settings window offers.
nonisolated struct SettingsOption: Identifiable, Sendable {
    /// The value, in the config's word for it.
    let value: String

    let title: LocalizedStringResource

    var id: String { value }

    init(_ value: String, _ title: LocalizedStringResource) {
        self.value = value
        self.title = title
    }
}
