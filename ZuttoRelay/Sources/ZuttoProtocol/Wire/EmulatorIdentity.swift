//
//  EmulatorIdentity.swift
//  Zutto
//

import SwiftTerm

/// Which terminal emulator this build reads output with: what SwiftTerm answers a
/// program that asks for its name and version (XTVERSION, `CSI > q`), such as
/// `SwiftTerm 1.99.6-hangar.13+1.99.6-hangar.13:`, with the tag it was built at, or
/// `SwiftTerm+21d5ded0979a:`, with the commit, where its build knew of no tag.
///
/// SwiftTerm does not hand out that text otherwise: it words it from its build
/// information where it answers (`Terminal.xtVersionIdentity`, which is internal), so
/// a terminal is asked, once.
nonisolated enum EmulatorIdentity {
    /// The identity of the SwiftTerm in this build.
    static let current = ask()

    /// What the answer starts with, `DCS > |`, and ends with, `ST`
    /// (`Terminal.swift` 5962–5968 at `6d86d9f`).
    private static let opening: [UInt8] = [0x1B, 0x50, 0x3E, 0x7C]
    private static let closing: [UInt8] = [0x1B, 0x5C]

    /// What stands for an emulator that did not answer as expected. No two of them
    /// are known to be the same, but they would compare as equal.
    private static let unknown = "unknown"

    private static func ask() -> String {
        // The terminal does not keep its delegate alive, so this does until it answered.
        let host = EmulatorAnswer()
        let terminal = Terminal(delegate: host, options: TerminalOptions.default)

        terminal.feed(byteArray: Array("\u{1B}[>q".utf8))

        let answer = host.sent

        guard answer.starts(with: opening), answer.suffix(closing.count) == closing[...] else {
            return unknown
        }

        let identity = answer.dropFirst(opening.count).dropLast(closing.count)

        guard !identity.isEmpty else {
            return unknown
        }

        return String(decoding: identity, as: UTF8.self)
    }
}
