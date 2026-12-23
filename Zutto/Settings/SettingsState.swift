//
//  SettingsState.swift
//  Zutto
//

/// Where the window is with changing its settings in the settings window. The values
/// themselves are the config's (`WorkspacesState.config`): a change goes into the file,
/// which is then read again.
nonisolated struct SettingsState: Equatable, Sendable {
    /// What the settings window is to do, until it did.
    var windowRequest: SettingsWindowRequest?

    /// What a control that is still being dragged or stepped gives so far, which is
    /// shown and not written yet. One change at most for each setting.
    var drafts: [ConfigEdit] = []

    /// What there is to choose from, as it was listed last.
    var choices = SettingsChoices()

    /// The question whether a command takes keys that something else has.
    var keyTakeover: KeyTakeover?

    /// Why the config could not be changed or opened, while the settings window says so.
    var failure: String?
}
