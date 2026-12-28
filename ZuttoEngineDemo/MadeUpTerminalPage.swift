//
//  MadeUpTerminalPage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// One of the engine's made-up terminals, as a tab's terminal is shown: what the
/// engine says of it as text, what covers it with its button, the terminal, the
/// row of buttons and the field for a message.
struct MadeUpTerminalPage: View {
    let name: MadeUpTerminal

    /// Whether the terminal is to have the keyboard, and what stands in the field
    /// for a message, for a picture of either.
    var hasKeyboard = false
    var message = ""

    @State private var terminal: TabTerminal?

    var body: some View {
        VStack(spacing: 0) {
            if let terminal {
                TerminalFacts(
                    cover: terminal.cover,
                    hasPicture: terminal.hasPicture,
                    takesInput: terminal.takesInput,
                    refusedInputs: terminal.refusedInputs,
                    doubtfulInput: terminal.doubtfulInput,
                    messageInDoubt: terminal.messageInDoubt?.text,
                    grid: terminal.grid,
                    isFocused: terminal.isFocused
                )

                CoverNotice(cover: terminal.cover) { action in
                    switch action {
                    case .tryAgain: terminal.tryAgain()
                    case .showHere: terminal.showHere()
                    case .startAgain: terminal.startAgain()
                    case .dealWithDoubt:
                        terminal.doubtfulInput = nil
                        terminal.messageInDoubt = nil
                    }
                }

                TerminalSurface(terminal)
                    .opacity(terminal.cover == nil ? 1 : 0.4)
                    .accessibilityIdentifier("terminal")

                KeyButtons(terminal: terminal)
                MessageField(terminal: terminal, message: message)
            }
        }
        .navigationTitle(name.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard terminal == nil else {
                return
            }

            let made = name.terminal()

            made.isFocused = hasKeyboard
            terminal = made
        }
    }
}
