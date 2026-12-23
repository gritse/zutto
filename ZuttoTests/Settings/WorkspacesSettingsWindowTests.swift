//
//  WorkspacesSettingsWindowTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the window does about the settings window: what is read again, and where a failure
/// is said.
struct WorkspacesSettingsWindowTests {
    @Test func writtenConfigIsReadAgainForTheAppearanceShown() {
        var state = WorkspacesState()

        state.isDark = true

        expect(.settings(.written), on: &state, effects: [.config(.load(isDark: true))])
    }

    @Test func configThatCannotBeOpenedIsSaidWhereThePersonAsked() {
        var state = WorkspacesState()

        state.frontWindow = .settings

        expect(.config(.openFailed(message: "No")), on: &state) { $0.settings.failure = "No" }
    }
}
