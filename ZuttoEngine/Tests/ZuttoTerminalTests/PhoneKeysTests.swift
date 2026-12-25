//
//  PhoneKeysTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import SwiftTerm
import Testing
import UIKit
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoTerminal

/// Keys and taps through the real view, in the Simulator, where the view's own way
/// of taking text decides what is written: modifiers that must not stay held, keys
/// that make no bytes, and a tap in a program that reads the mouse.
@MainActor
@Suite(.serialized)
struct PhoneKeysTests {
    private let played = PlayedShell()

    private var shell: any TabShelling {
        played.shell
    }

    private var written: String {
        played.client.written
    }

    /// `ctrl` and `option` on one character: neither is held for the next key.
    @Test func ctrlAndOptionOnOneCharacterLeaveNothingHeld() async throws {
        try await played.painted()

        shell.press(.character("c"), with: [.control, .option])
        #expect(await played.eventually { written == "\u{03}" })
        #expect(!shell.holdsControl)

        shell.type("x")
        #expect(await played.eventually { written == "\u{03}x" })

        // `option` alone is the escape before the character, once.
        shell.press(.character("b"), with: .option)
        shell.type("y")
        #expect(await played.eventually { written == "\u{03}x\u{1B}by" })
    }

    /// `ctrl` with a character that has no control character, as `ą` or a text that
    /// was composed: the view makes no bytes, and nothing is written, counted or put
    /// in doubt.
    @Test func ctrlWithACharacterThatHasNoneWritesNothing() async throws {
        var refused = 0

        played.session.onRefused = { refused += 1 }

        try await played.painted()

        let view = try #require(played.view)

        shell.holdsControl = true
        view.insertText("ą")
        await played.settle()

        #expect(played.writes.isEmpty)
        #expect(played.session.unconfirmed == nil)

        shell.holdsControl = true
        view.setMarkedText("n", selectedRange: NSRange(location: 1, length: 0))
        view.insertText("你")
        await played.settle()

        #expect(played.writes.isEmpty)
        #expect(played.session.unconfirmed == nil)

        // Nor while the attach takes no input.
        played.session.takesInput = false
        shell.holdsControl = true
        view.insertText("ą")
        await played.settle()

        #expect(refused == 0)

        // Without `ctrl` they are typed as they are.
        played.session.takesInput = true
        shell.holdsControl = false
        view.insertText("ą")
        #expect(await played.eventually { written == "ą" })
        #expect(played.session.unconfirmed == .keys)
    }

    /// A tap in a program that reads the mouse is reported in the terminal's own
    /// words, which is no typing: sent while the attach takes input and nothing is
    /// in doubt for it, dropped otherwise and not counted.
    @Test func aTapInAProgramThatReadsTheMouseIsNoTyping() async throws {
        var refused = 0

        played.session.onRefused = { refused += 1 }

        try await played.painted("\u{1B}[?1000h\u{1B}[?1006h")

        let view = try #require(played.view)

        #expect(view.forwardTap(at: CGPoint(x: 30, y: 30)))
        #expect(await played.eventually { written.hasPrefix("\u{1B}[<0;") && written.hasSuffix("m") })
        #expect(played.session.unconfirmed == nil)

        let before = written

        played.session.takesInput = false
        _ = view.forwardTap(at: CGPoint(x: 30, y: 30))
        await played.settle()

        #expect(written == before)
        #expect(refused == 0)
    }

    /// The view's element has a name for whoever has the screen read out, and a
    /// program's bell is silent.
    @Test func theViewHasANameAndItsBellIsSilent() async throws {
        try await played.painted()

        let view = try #require(played.view)

        #expect(view.isAccessibilityElement)
        #expect(view.accessibilityLabel == "Terminal")

        // What was typed is in no value, as at a prompt for a password that shows
        // nothing: the input system holds it until Return, and the element must not
        // say it.
        view.insertText("hunter2")
        #expect(await played.eventually { written == "hunter2" })
        #expect(view.accessibilityValue == nil)
        #expect((view.value(forKey: "accessibilityValue") as? String) == nil)

        // Nothing corrects, completes or offers words in what is typed.
        #expect(view.autocorrectionType == .no)
        #expect(view.spellCheckingType == .no)
        #expect(view.inlinePredictionType == .no)
        #expect(!view.isSecureTextEntry)

        // Nothing to hear or feel in a test: it is called, and returns.
        view.bell(source: view)
    }
}

#endif
