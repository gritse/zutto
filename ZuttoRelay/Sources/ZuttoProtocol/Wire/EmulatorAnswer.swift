//
//  EmulatorAnswer.swift
//  Zutto
//

import SwiftTerm

/// What a terminal that is asked which emulator it is has in place of a window: it
/// keeps what the terminal sends back, and nothing else (`EmulatorIdentity`).
nonisolated final class EmulatorAnswer: TerminalDelegate {
    /// What the terminal sent.
    private(set) var sent: [UInt8] = []

    func send(source: Terminal, data: ArraySlice<UInt8>) {
        sent.append(contentsOf: data)
    }
}
