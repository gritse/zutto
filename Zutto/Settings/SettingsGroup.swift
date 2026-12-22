//
//  SettingsGroup.swift
//  Zutto
//

/// Rows of a pane that belong together.
nonisolated struct SettingsGroup: Identifiable, Sendable {
    let rows: [SettingsRow]

    /// Its first row's.
    var id: String { rows.first?.id ?? "" }

    init(_ rows: SettingsRow...) {
        self.rows = rows
    }
}
