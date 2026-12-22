//
//  WorkspacesStore+Settings.swift
//  Zutto
//

import Foundation

// What the settings window reads and binds to. A control may write the value it shows
// back to its binding, as a number field does when it loses the keyboard: that is no
// change, and nothing is written for it.

extension WorkspacesStore {
    var settingsForm: SettingsForm {
        observed(\.settingsForm, as: \.settingsForm)
    }

    var settingsWindowRequest: SettingsWindowRequest? {
        observed(\.settings.windowRequest, as: \.settingsWindowRequest)
    }

    /// Whether the settings window is in front, and the menu is not about this one.
    var isSettingsWindowInFront: Bool {
        observed(\.settings.isWindowInFront, as: \.isSettingsWindowInFront)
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

    /// Whether a setting has another value than the one that turns it off.
    subscript(setting key: String, on on: String, off off: String) -> Bool {
        get {
            settingsForm.choice(key) != off
        }
        set {
            if newValue != self[setting: key, on: on, off: off] {
                send(.settings(.changed([.set(key: key, value: newValue ? on : off)])))
            }
        }
    }

    /// The word a setting has, among a few.
    subscript(settingChoice key: String) -> String {
        get {
            settingsForm.choice(key)
        }
        set {
            if newValue != self[settingChoice: key] {
                send(.settings(.changed([.set(key: key, value: newValue)])))
            }
        }
    }

    /// The number a setting has, as it is typed.
    subscript(settingNumber key: String, in range: ClosedRange<Double>) -> Double {
        get {
            settingsForm.number(key)
        }
        set {
            let number = SettingsForm.number(newValue, for: key, in: range)

            if number != settingsForm.number(key) {
                send(.settings(.changed([.set(key: key, value: ConfigNumber.text(number))])))
            }
        }
    }

    /// The number a setting has, as a stepper or a slider goes through values.
    subscript(steppedSetting key: String, in range: ClosedRange<Double>) -> Double {
        get {
            settingsForm.number(key)
        }
        set {
            let number = SettingsForm.number(newValue, for: key, in: range)

            if number != settingsForm.number(key) {
                send(.settings(.adjusted(.set(key: key, value: ConfigNumber.text(number)))))
            }
        }
    }

    /// Whether the config gives the size the window opens at. Both sides are given, or
    /// neither counts.
    var settingsGiveWindowSize: Bool {
        get {
            settingsForm.config.windowGrid != nil
        }
        set {
            guard newValue != settingsGiveWindowSize else {
                return
            }

            send(.settings(.changed(
                newValue
                    ? [.set(key: "window-width", value: "80"), .set(key: "window-height", value: "24")]
                    : [.reset(key: "window-width"), .reset(key: "window-height")]
            )))
        }
    }

    var settingsScrollMultiplier: ScrollMultiplier {
        get {
            settingsForm.config.scrollMultiplier
        }
        set {
            let multiplier = ScrollMultiplier(precision: newValue.precision, discrete: newValue.discrete)

            if multiplier != settingsScrollMultiplier {
                send(.settings(.changed([.set(key: "mouse-scroll-multiplier", value: multiplier.configValue)])))
            }
        }
    }
}
