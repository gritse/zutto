//
//  KeyStrokeEventTests.swift
//  HangarTests
//

import AppKit
import Carbon.HIToolbox
import Testing
@testable import HangarKit

/// Turning a key press into the stroke a binding names. Only named keys are tried: which
/// character another key gives depends on the keyboard layout of the Mac running the tests.
@MainActor
struct KeyStrokeEventTests {
    private func keyDown(_ keyCode: Int, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: UInt16(keyCode)
            )
        )
    }

    @Test func commandBackspaceIsReadAsCommandDelete() throws {
        let event = try keyDown(kVK_Delete, .command)

        #expect(KeyStroke(event: event) == KeyStroke(.delete, modifiers: .command))
    }

    @Test func optionArrowIsReadWithItsDirection() throws {
        #expect(KeyStroke(event: try keyDown(kVK_LeftArrow, .option)) == KeyStroke(.leftArrow, modifiers: .option))
        #expect(KeyStroke(event: try keyDown(kVK_RightArrow, .option)) == KeyStroke(.rightArrow, modifiers: .option))
    }

    @Test func everyModifierIsRead() throws {
        let event = try keyDown(kVK_Return, [.command, .shift, .control, .option])

        #expect(KeyStroke(event: event) == KeyStroke(.enter, modifiers: [.command, .shift, .control, .option]))
    }

    @Test func otherFlagsAreLeftOut() throws {
        // Arrow keys carry the function and number-pad flags.
        let event = try keyDown(kVK_UpArrow, [.command, .function, .numericPad])

        #expect(KeyStroke(event: event) == KeyStroke(.upArrow, modifiers: .command))
    }

    @Test func pressedKeyFindsItsDefaultText() throws {
        let stroke = try #require(KeyStroke(event: try keyDown(kVK_Delete, .command)))

        #expect(Keybindings().text(for: stroke) == "\u{15}")
    }
}
