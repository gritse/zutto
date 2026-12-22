//
//  WorkspacesSettingsWindowTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the window does about the settings window: what is in front, what is read again,
/// and where a failure is said.
struct WorkspacesSettingsWindowTests {
    @Test func windowThatBecomesKeyIsInFrontInsteadOfTheSettings() {
        var state = WorkspacesState()

        state.isWindowKey = false
        state.settings.isWindowInFront = true

        expect(.windowKeyChanged(isKey: true), on: &state) {
            $0.isWindowKey = true
            $0.settings.isWindowInFront = false
        }
    }

    @Test func windowThatLosesTheKeyboardLeavesTheSettingsInFront() {
        var state = WorkspacesState()

        state.settings.isWindowInFront = true

        expect(.windowKeyChanged(isKey: false), on: &state) { $0.isWindowKey = false }
    }

    @Test func writtenConfigIsReadAgainForTheAppearanceShown() {
        var state = WorkspacesState()

        state.isDark = true

        expect(.settings(.written), on: &state, effects: [.config(.load(isDark: true))])
    }

    @Test func configThatCannotBeOpenedIsSaidWhereThePersonAsked() {
        var state = WorkspacesState()

        state.settings.isWindowInFront = true

        expect(.config(.openFailed(message: "No")), on: &state) { $0.settings.failure = "No" }
    }
}
