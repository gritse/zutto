//
//  WorkspacesStore+Settings.swift
//  Zutto
//

// What the settings window reads and binds to. Writing one sends what the new value
// changes in the config, which the form knows (`SettingsForm+Edits.swift`).

extension WorkspacesStore {
    var settingsForm: SettingsForm {
        observed(\.settingsForm, as: \.settingsForm)
    }

    var shortcutsTable: ShortcutsTable {
        observed(\.shortcutsTable, as: \.shortcutsTable)
    }

    var settingsWindowRequest: SettingsWindowRequest? {
        observed(\.settings.windowRequest, as: \.settingsWindowRequest)
    }

    /// Why the config could not be changed, while the settings window says so. Clearing
    /// it puts the failure away.
    var settingsFailure: String? {
        get {
            observed(\.settings.failure, as: \.settingsFailure)
        }
        set {
            if newValue == nil {
                send(.settings(.failureDismissed))
            }
        }
    }

    /// The question whether a command takes keys that something else has. Dismissing it
    /// leaves them.
    var settingsKeyTakeover: KeyTakeover? {
        get {
            observed(\.settings.keyTakeover, as: \.settingsKeyTakeover)
        }
        set {
            if newValue == nil {
                send(.settings(.takeoverDeclined))
            }
        }
    }

    /// Whether a setting has another value than the one that turns it off.
    subscript(setting key: String, on on: String, off off: String) -> Bool {
        get {
            settingsForm.isOn(key, off: off)
        }
        set {
            send(.settings(.changed(settingsForm.edits(turning: key, isOn: newValue, on: on, off: off))))
        }
    }

    /// The word a setting has, among a few.
    subscript(settingChoice key: String) -> String {
        get {
            settingsForm.choice(key)
        }
        set {
            send(.settings(.changed(settingsForm.edits(choosing: newValue, for: key))))
        }
    }

    /// The number a setting has, as it is typed.
    subscript(settingNumber key: String, in range: ClosedRange<Double>) -> Double {
        get {
            settingsForm.number(key)
        }
        set {
            send(.settings(.changed(settingsForm.edits(entering: newValue, for: key, in: range))))
        }
    }

    /// The number a setting has, as a stepper or a slider goes through values.
    subscript(steppedSetting key: String, in range: ClosedRange<Double>) -> Double {
        get {
            settingsForm.number(key)
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(entering: newValue, for: key, in: range))))
        }
    }

    /// Whether the config gives the size the window opens at.
    var settingsGiveWindowSize: Bool {
        get {
            settingsForm.givesWindowSize
        }
        set {
            send(.settings(.changed(settingsForm.edits(givingWindowSize: newValue))))
        }
    }

    subscript(settingWindowSize side: WindowSizeSide) -> Double {
        get {
            settingsForm.number(side.key)
        }
        set {
            send(.settings(.changed(settingsForm.edits(entering: newValue, for: side))))
        }
    }

    /// The programs that come back with their tabs.
    var settingsPrograms: [String] {
        get {
            settingsForm.programs
        }
        set {
            send(.settings(.changed(settingsForm.edits(listing: newValue))))
        }
    }

    var settingsScrollMultiplier: ScrollMultiplier {
        get {
            settingsForm.scrollMultiplier
        }
        set {
            send(.settings(.changed(settingsForm.edits(scrollingBy: newValue))))
        }
    }
}
