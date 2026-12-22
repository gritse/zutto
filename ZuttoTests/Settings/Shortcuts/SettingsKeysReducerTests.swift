//
//  SettingsKeysReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Recording a command's keys: written at once, or after the question whether they are
/// taken from what has them.
struct SettingsKeysReducerTests {
    private static let commandJ = KeyStroke(.character("j"), modifiers: .command)
    private static let commandT = KeyStroke(.character("t"), modifiers: .command)

    private func reduce(_ settings: inout SettingsState, _ action: SettingsAction, lines: [String] = []) -> [SettingsEffect] {
        settingsReduce(settings: &settings, action: action, keybindings: Keybindings(lines: lines)).effects
    }

    @Test func freeKeysAreWritten() {
        var settings = SettingsState()

        #expect(reduce(&settings, .keysRecorded(Self.commandJ, for: .clearScreen)) == [.write([.setKeys(Self.commandJ, of: .clearScreen)])])
        #expect(settings == SettingsState())
    }

    @Test func keysAreTakenAway() {
        var settings = SettingsState()

        #expect(reduce(&settings, .keysRecorded(nil, for: .newTab)) == [.write([.setKeys(nil, of: .newTab)])])
    }

    @Test(arguments: [(commandT, AppCommand.newTab), (nil, .unsplitAll), (KeyStroke(.character("j"), modifiers: .shift), .newTab)] as [(KeyStroke?, AppCommand)])
    func keysTheCommandHasAndThoseItCannotHaveChangeNothing(stroke: KeyStroke?, command: AppCommand) {
        var settings = SettingsState()

        #expect(reduce(&settings, .keysRecorded(stroke, for: command)).isEmpty)
        #expect(settings == SettingsState())
    }

    @Test func keysOfAnotherCommandAreAskedAbout() throws {
        var settings = SettingsState()

        #expect(reduce(&settings, .keysRecorded(Self.commandT, for: .clearScreen)).isEmpty)

        let takeover = try #require(settings.keyTakeover)

        #expect(takeover.stroke == Self.commandT && takeover.command == .clearScreen && takeover.owner == .newTab)
    }

    @Test func keysThatTypeTextAreAskedAbout() throws {
        var settings = SettingsState()

        #expect(reduce(&settings, .keysRecorded(Self.commandJ, for: .clearScreen), lines: ["cmd+j=text:x"]).isEmpty)
        #expect(try #require(settings.keyTakeover).owner == nil)
    }

    @Test func yesWritesTheKeys() {
        var settings = SettingsState(keyTakeover: KeyTakeover(of: Self.commandT, for: .clearScreen, in: Keybindings()))

        #expect(reduce(&settings, .takeoverAccepted) == [.write([.setKeys(Self.commandT, of: .clearScreen)])])
        #expect(settings == SettingsState())
    }

    @Test func yesToNoQuestionWritesNothing() {
        var settings = SettingsState()

        #expect(reduce(&settings, .takeoverAccepted).isEmpty)
    }

    @Test(arguments: [SettingsAction.paneLeft, .windowClosed])
    func questionNobodyAnsweredGoesWithItsTab(action: SettingsAction) {
        var settings = SettingsState(keyTakeover: KeyTakeover(of: Self.commandT, for: .clearScreen, in: Keybindings()))

        #expect(reduce(&settings, action) == [.closeColorPanel])
        #expect(settings == SettingsState())
    }

    @Test func noLeavesTheKeys() {
        var settings = SettingsState(keyTakeover: KeyTakeover(of: Self.commandT, for: .clearScreen, in: Keybindings()))

        #expect(reduce(&settings, .takeoverDeclined).isEmpty)
        #expect(settings == SettingsState())
    }
}
