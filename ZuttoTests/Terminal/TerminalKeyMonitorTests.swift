//
//  TerminalKeyMonitorTests.swift
//  ZuttoTests
//

import AppKit
import Carbon.HIToolbox
import Testing
@testable import Zutto

/// Key presses before the terminal gets them: which are a command's, and what else reaches
/// the program. Named keys alone are tried, as in `KeyStrokeEventTests`: what another key
/// types depends on the Mac's keyboard layout. The window is never shown.
@MainActor
struct TerminalKeyMonitorTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: .titled, backing: .buffered, defer: false)
    private let closeGuard = WindowCloseGuard()
    private let terminal = RelayedTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    private let typed = Typed()

    private final class Typed {
        var bytes: [UInt8] = []
        var text: String { String(decoding: bytes, as: UTF8.self) }
    }

    init() {
        window.isReleasedWhenClosed = false
        closeGuard.install(on: window)
        terminal.config = Config()
        terminal.onInput = { [typed] in typed.bytes += $0 }
        window.contentView?.addSubview(terminal)
        window.makeFirstResponder(terminal)
    }

    private func press(_ keyCode: Int, _ flags: NSEvent.ModifierFlags, characters: String = "") throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(keyCode)
        ))
    }

    /// Presses the keys, of which `stroke` is a command's.
    ///
    /// - Returns: Whether the terminal is left to take them, and what the command was asked.
    private func handle(_ event: NSEvent, command stroke: KeyStroke? = nil) -> (isLeft: Bool, performed: [KeyStroke]) {
        var performed: [KeyStroke] = []

        let left = TerminalKeyMonitor.handle(event) { pressed in
            guard pressed == stroke else {
                return false
            }

            performed.append(pressed)

            return true
        }

        return (left != nil, performed)
    }

    // MARK: Commands

    @Test func commandWinsOverTheTerminalAndOverTextOnTheKeys() throws {
        let optionLeft = KeyStroke(.leftArrow, modifiers: .option)

        // By themselves they type Esc and b.
        let result = handle(try press(kVK_LeftArrow, .option), command: optionLeft)

        #expect(!result.isLeft)
        #expect(result.performed == [optionLeft])
        #expect(typed.text.isEmpty)
    }

    /// A command types nothing, so it works in a tab that waits for its machine, as one with
    /// Command does. Everything else is refused there.
    @Test func tabThatWaitsForItsMachineTakesCommandsAlone() throws {
        terminal.refusesTyping = true

        let optionReturn = KeyStroke(.enter, modifiers: .option)

        #expect(handle(try press(kVK_Return, .option), command: optionReturn).performed == [optionReturn])
        #expect(!handle(try press(kVK_Return, .option)).isLeft)
        #expect(!handle(try press(kVK_LeftArrow, .option)).isLeft)
        #expect(typed.text.isEmpty)
    }

    @Test func textThatIsEditedInTheWindowKeepsItsKeys() throws {
        let field = NSTextView(frame: .zero)

        window.contentView?.addSubview(field)
        window.makeFirstResponder(field)

        let result = handle(try press(kVK_LeftArrow, .option), command: KeyStroke(.leftArrow, modifiers: .option))

        #expect(result.isLeft)
        #expect(result.performed.isEmpty)
    }

    /// As About Zutto and the settings: which commands do something there is the state's to say.
    @Test func otherWindowsGiveACommandItsKeysToo() throws {
        let optionLeft = KeyStroke(.leftArrow, modifiers: .option)

        window.delegate = nil
        window.contentView = NSView()

        #expect(handle(try press(kVK_LeftArrow, .option), command: optionLeft).performed == [optionLeft])
    }

    @Test func fieldThatRecordsKeysKeepsThem() throws {
        let optionLeft = KeyStroke(.leftArrow, modifiers: .option)
        let field = ShortcutRecorderButton()

        window.contentView?.addSubview(field)
        field.performClick(nil)

        #expect(field.isRecording)
        #expect(handle(try press(kVK_LeftArrow, .option), command: optionLeft).performed.isEmpty)

        window.makeFirstResponder(nil)

        #expect(handle(try press(kVK_LeftArrow, .option), command: optionLeft).performed == [optionLeft])
    }

    @Test func popoverKeepsItsKeys() throws {
        let popover = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered, defer: false)

        popover.isReleasedWhenClosed = false
        popover.addChildWindow(window, ordered: .above)
        defer { popover.removeChildWindow(window) }

        #expect(handle(try press(kVK_LeftArrow, .option), command: KeyStroke(.leftArrow, modifiers: .option)).performed.isEmpty)
    }

    // MARK: Return

    /// ⌥↩ types Esc and Return also where Option types characters: it has none for Return.
    @Test(arguments: ["true", "false", "left", "right"])
    func optionReturnIsAlt(optionAsAlt: String) throws {
        terminal.config = Config(values: ["macos-option-as-alt": [optionAsAlt]])

        let event = try press(kVK_Return, .option, characters: "\r")

        #expect(handle(event).isLeft)

        terminal.keyDown(with: event)

        #expect(typed.text == "\u{1B}\r")
    }

    /// Whichever of them opens context menus on this Mac.
    @Test(arguments: [NSEvent.ModifierFlags.control, .option, [.control, .shift]])
    func returnThatOpensContextMenusGoesToTheProgram(flags: NSEvent.ModifierFlags) throws {
        let event = try press(kVK_Return, flags, characters: "\r")

        _ = handle(event)
        terminal.contextMenuKeyDown(event)

        #expect(typed.text.hasSuffix("\r"))
    }

    @Test func otherKeyThatOpensContextMenusTypesNothing() throws {
        #expect(!terminal.takesContextMenuKey(try press(kVK_F10, .shift)))
        #expect(!terminal.takesContextMenuKey(try press(kVK_Return, .command, characters: "\r")))
        #expect(typed.text.isEmpty)
    }
}
