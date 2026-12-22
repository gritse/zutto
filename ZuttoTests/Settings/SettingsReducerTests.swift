//
//  SettingsReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// The settings window's part of the state, one action at a time.
struct SettingsReducerTests {
    private static let size = ConfigEdit.set(key: "font-size", value: "14")

    private func expect(
        _ action: SettingsAction,
        on settings: inout SettingsState,
        effects expected: [SettingsEffect] = [],
        didWrite: Bool = false,
        keybindings: Keybindings = Keybindings(),
        sourceLocation: SourceLocation = #_sourceLocation,
        changes: (inout SettingsState) -> Void = { _ in }
    ) {
        var expectedState = settings

        changes(&expectedState)

        let result = settingsReduce(settings: &settings, action: action, keybindings: keybindings)

        #expect(settings == expectedState, sourceLocation: sourceLocation)
        #expect(result.effects == expected, sourceLocation: sourceLocation)
        #expect(result.didWrite == didWrite, sourceLocation: sourceLocation)
    }

    // MARK: The window

    @Test func openingIsAskedOfTheWindow() {
        var settings = SettingsState()

        expect(.openRequested, on: &settings) { $0.windowRequest = .open }
    }

    @Test func closingIsAskedOfTheWindow() {
        var settings = SettingsState(isWindowInFront: true)

        expect(.closeRequested, on: &settings) { $0.windowRequest = .close }
    }

    @Test func requestThatWasCarriedOutIsForgotten() {
        var settings = SettingsState(windowRequest: .open)

        expect(.windowRequestDone, on: &settings) { $0.windowRequest = nil }
    }

    @Test func windowThatBecomesKeyIsInFront() {
        var settings = SettingsState()

        expect(.windowKeyChanged(isKey: true), on: &settings, effects: [.listChoices]) { $0.isWindowInFront = true }
    }

    /// Its own alert and the panel of colours take the keyboard from it.
    @Test func windowThatLosesTheKeyboardStaysInFront() {
        var settings = SettingsState(isWindowInFront: true)

        expect(.windowKeyChanged(isKey: false), on: &settings)
    }

    @Test func windowThatClosesIsNotInFrontAndAsksForNothing() {
        var settings = SettingsState(isWindowInFront: true, windowRequest: .close)

        expect(.windowClosed, on: &settings, effects: [.closeColorPanel]) {
            $0.isWindowInFront = false
            $0.windowRequest = nil
        }
    }

    // MARK: What there is to choose from

    @Test func whatWasListedIsKept() {
        let choices = SettingsChoices(themes: ["Nord"], fonts: ["Menlo"], sounds: ["Glass"])
        var settings = SettingsState()

        expect(.choicesListed(choices), on: &settings) { $0.choices = choices }
    }

    @Test func soundThatWasChosenIsHeardWithItsWrite() {
        let edits = [ConfigEdit.set(key: "attention-sound", value: "Glass")]
        var settings = SettingsState()

        expect(.soundChosen(edits, heard: .named("Glass")), on: &settings, effects: [.write(edits, heard: .named("Glass"))])
    }

    @Test func soundThatWasThereIsNotHeard() {
        var settings = SettingsState()

        expect(.soundChosen([], heard: .named("Glass")), on: &settings)
    }

    @Test func panelOfColoursGoesWithTheTabItsWellsAreOn() {
        var settings = SettingsState()

        expect(.paneLeft, on: &settings, effects: [.closeColorPanel])
    }

    // MARK: Changes

    @Test func changeIsWrittenAtOnce() {
        var settings = SettingsState()

        expect(.changed([Self.size]), on: &settings, effects: [.write([Self.size])])
    }

    @Test func changeTakesWhatWaitedWithIt() {
        let padding = ConfigEdit.set(key: "window-padding-x", value: "4")
        var settings = SettingsState(drafts: [padding])

        expect(.changed([Self.size]), on: &settings, effects: [.write([padding, Self.size])]) {
            $0.drafts = []
        }
    }

    @Test(arguments: [
        [ConfigEdit.set(key: "font-size", value: "big")],
        [size, .set(key: "theme", value: "a\nb")],
        [],
    ])
    func changeZuttoCouldNotReadIsNotWritten(edits: [ConfigEdit]) {
        var settings = SettingsState()

        expect(.changed(edits), on: &settings)
    }

    @Test func adjustmentIsShownAndWaits() {
        var settings = SettingsState()

        expect(.adjusted([Self.size]), on: &settings, effects: [.writeAfterPause]) { $0.drafts = [Self.size] }
    }

    @Test func laterAdjustmentTakesThePlaceOfTheOneBefore() {
        let padding = ConfigEdit.set(key: "window-padding-x", value: "4")
        var settings = SettingsState(drafts: [Self.size, padding])

        expect(.adjusted([.set(key: "font-size", value: "15")]), on: &settings, effects: [.writeAfterPause]) {
            $0.drafts = [padding, .set(key: "font-size", value: "15")]
        }
    }

    @Test func adjustmentZuttoCouldNotReadIsDropped() {
        var settings = SettingsState()

        expect(.adjusted([.set(key: "font-size", value: "0")]), on: &settings)
    }

    @Test(arguments: [SettingsAction.pauseEnded, .windowKeyChanged(isKey: false)])
    func whatWaitedIsWrittenOnceThePersonPausesOrLeaves(action: SettingsAction) {
        var settings = SettingsState(drafts: [Self.size])

        expect(action, on: &settings, effects: [.write([Self.size])]) { $0.drafts = [] }
    }

    @Test func whatWaitedIsWrittenAsTheWindowCloses() {
        var settings = SettingsState(drafts: [Self.size])

        expect(.windowClosed, on: &settings, effects: [.write([Self.size]), .closeColorPanel]) { $0.drafts = [] }
    }

    @Test func pauseWithNothingWaitingWritesNothing() {
        var settings = SettingsState()

        expect(.pauseEnded, on: &settings)
    }

    // MARK: The outcome

    @Test func writtenConfigIsToBeReadAgain() {
        var settings = SettingsState()

        expect(.written, on: &settings, didWrite: true)
    }

    @Test func failureIsSaid() {
        var settings = SettingsState()

        expect(.writeFailed(message: "No"), on: &settings) { $0.failure = "No" }
    }

    @Test func failureThatWasReadIsForgotten() {
        var settings = SettingsState(failure: "No")

        expect(.failureDismissed, on: &settings) { $0.failure = nil }
    }
}
