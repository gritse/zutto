//
//  ShellWriter.swift
//  Hangar
//

import SwiftTerm

/// Writes to a shell's pty, from wherever there is something to write: the main actor,
/// where the view hands on what is typed, and the relay's actor, where the headless
/// terminal answers.
///
/// `@unchecked Sendable`: SwiftTerm does not mark `LocalProcess` as `Sendable`, but
/// `send(data:)` reads its state under a lock and hands the bytes to a serial queue
/// (`LocalProcess.swift` 382–427 at `6d86d9f`), and SwiftTerm's own views call it from
/// the thread that reads the output and from the main thread alike. Each call writes its
/// bytes whole. Two calls at the same moment are written in either order, as an answer
/// and a key pressed at the same moment always were.
nonisolated struct ShellWriter: @unchecked Sendable {
    let process: LocalProcess

    func write(_ bytes: ArraySlice<UInt8>) {
        process.send(data: bytes)
    }
}
