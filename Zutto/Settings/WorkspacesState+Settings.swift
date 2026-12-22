//
//  WorkspacesState+Settings.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// What the settings window shows of each setting.
    var settingsForm: SettingsForm {
        SettingsForm(config: config, drafts: settings.drafts)
    }

    /// What its Shortcuts tab lists.
    var shortcutsTable: ShortcutsTable {
        ShortcutsTable(config: config)
    }
}
