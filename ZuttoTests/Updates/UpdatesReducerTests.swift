//
//  UpdatesReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the window does with a check the person asks for, and with what the updater
/// says of whether one can be asked for.
struct UpdatesReducerTests {
    @Test func checkAskedWhileTheUpdaterCanIsMade() {
        var state = WorkspacesState()

        state.updates.canCheck = true

        expect(.updates(.checkRequested), on: &state, effects: [.updates(.check)])
    }

    @Test func checkAskedWhileTheUpdaterCannotIsDropped() {
        var state = WorkspacesState()

        expect(.updates(.checkRequested), on: &state)
    }

    @Test func updaterThatCanCheckIsNoted() {
        var state = WorkspacesState()

        expect(.updates(.canCheckChanged(true)), on: &state) {
            $0.updates.canCheck = true
        }
    }

    @Test func updaterThatCannotCheckAnyMoreIsNoted() {
        var state = WorkspacesState()

        state.updates.canCheck = true

        expect(.updates(.canCheckChanged(false)), on: &state) {
            $0.updates.canCheck = false
        }
    }
}
