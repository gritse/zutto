//
//  ShortcutRecorderTests.swift
//  ZuttoTests
//

import AppKit
import Carbon.HIToolbox
import Testing
@testable import Zutto

/// Key presses while a command's keys are recorded. Named keys alone are tried, as in
/// `KeyStrokeEventTests`: what another key types depends on the Mac's keyboard layout.
@MainActor
struct ShortcutRecorderTests {
    private func keyDown(_ keyCode: Int, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(keyCode)
        ))
    }

    @Test func bareKeysOfTheFieldAreNoShortcuts() throws {
        #expect(RecordedKey(try keyDown(kVK_Escape)) == .cancel)
        #expect(RecordedKey(try keyDown(kVK_Delete)) == .clear)
        #expect(RecordedKey(try keyDown(kVK_Tab)) == .moveOn)
        #expect(RecordedKey(try keyDown(kVK_Tab, .shift)) == .moveOn)
    }

    @Test func keysWithAModifierAreTheCommands() throws {
        #expect(RecordedKey(try keyDown(kVK_Escape, .command)) == .stroke(KeyStroke(.escape, modifiers: .command)))
        #expect(RecordedKey(try keyDown(kVK_Tab, .control)) == .stroke(KeyStroke(.tab, modifiers: .control)))
        #expect(RecordedKey(try keyDown(kVK_LeftArrow, [.option, .function, .numericPad])) == .stroke(KeyStroke(.leftArrow, modifiers: .option)))
    }

    private static let refused: [(Int, NSEvent.ModifierFlags)] = [
        (kVK_Return, []), (kVK_UpArrow, .shift), (kVK_F5, .command), (kVK_Home, .command), (kVK_ForwardDelete, .command),
        // The Mac's own: Force Quit.
        (kVK_Escape, [.command, .option]),
    ]

    @Test(arguments: refused)
    func typingAndKeysWithoutANameAreRefused(keyCode: Int, flags: NSEvent.ModifierFlags) throws {
        #expect(RecordedKey(try keyDown(keyCode, flags)) == .refused)
    }

    // MARK: The field

    /// A field in a window that is never shown.
    private func makeField() -> (NSWindow, ShortcutRecorderButton) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: .titled, backing: .buffered, defer: true)
        let field = ShortcutRecorderButton()

        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(field)

        return (window, field)
    }

    @Test func fieldTakesKeysOnlyOnceItWasClicked() throws {
        let (window, field) = makeField()
        var recorded: [KeyStroke?] = []

        field.record = { recorded.append($0) }

        #expect(try !field.performKeyEquivalent(with: keyDown(kVK_LeftArrow, .command)))

        field.performClick(nil)

        #expect(field.isRecording)
        #expect(window.firstResponder === field)
        #expect(try field.performKeyEquivalent(with: keyDown(kVK_LeftArrow, .command)))
        #expect(recorded == [KeyStroke(.leftArrow, modifiers: .command)])
        #expect(!field.isRecording)
    }

    @Test func refusedKeyLeavesTheFieldRecording() throws {
        let (window, field) = makeField()
        var recorded: [KeyStroke?] = []

        field.record = { recorded.append($0) }
        field.performClick(nil)

        #expect(try field.performKeyEquivalent(with: keyDown(kVK_F5, .command)))
        #expect(field.isRecording)

        field.keyDown(with: try keyDown(kVK_Delete))

        #expect(recorded == [nil])
        #expect(window.firstResponder === field)
    }

    @Test func escapeAndLosingTheKeyboardEndTheRecording() throws {
        let (window, field) = makeField()

        field.stroke = KeyStroke(.leftArrow, modifiers: .command)
        field.performClick(nil)
        field.keyDown(with: try keyDown(kVK_Escape))

        #expect(!field.isRecording)
        #expect(field.title == "⌘←")

        field.performClick(nil)
        window.makeFirstResponder(nil)

        #expect(!field.isRecording)

        field.performClick(nil)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)

        #expect(!field.isRecording)
    }
}
