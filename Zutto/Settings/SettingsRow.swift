//
//  SettingsRow.swift
//  Zutto
//

import Foundation

/// One row of a pane: a label on the left, the control of one setting on the right, and
/// under it, in grey, what the label does not say.
nonisolated struct SettingsRow: Identifiable, Sendable {
    /// The settings the control changes, which its reset takes out of the config: one, or
    /// a few that only count together. None for a row that is no setting.
    let keys: [String]

    /// What stands on the left, with its colon, or `nil` when the row above says it.
    let label: LocalizedStringResource?

    let control: SettingsControl

    let explanation: LocalizedStringResource?

    var id: String { keys.first ?? "" }

    init(_ keys: [String], label: LocalizedStringResource? = nil, _ control: SettingsControl, explanation: LocalizedStringResource? = nil) {
        self.keys = keys
        self.label = label
        self.control = control
        self.explanation = explanation
    }
}
