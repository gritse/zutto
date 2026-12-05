//
//  RemoteDestination.swift
//  Hangar
//

import Foundation

/// Where `ssh` is told to connect for a remote machine: a host alias from the person's
/// ssh configuration, `user@host`, or anything else `ssh` takes as a destination.
///
/// A destination is only ever made from a text that passed the check, so whoever is
/// handed one, as what starts `ssh` is, cannot be handed an option in its place. The
/// check is the one herdr-core makes (`check_target`): it keeps out what `ssh` would
/// not take as a destination at all, and leaves everything else for `ssh` to judge.
nonisolated struct RemoteDestination: Equatable, Sendable {
    /// Why a text is not taken as a destination.
    nonisolated enum Rejection: Error, Equatable, Sendable {
        /// There is nothing in it but blanks.
        case empty

        /// It starts with `-`, which `ssh` would read as an option, not as where to connect.
        case startsWithDash

        /// It has a blank or a control character in it, which no destination has.
        case hasBlankOrControlCharacter
    }

    /// The destination as `ssh` is given it, with no blanks around it.
    let text: String

    /// - Parameter text: The destination as the person wrote it. Blanks around it are dropped.
    init(_ text: String) throws(Rejection) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else {
            throw .empty
        }

        // The first byte decides, as it does for `ssh`. A dash with a combining mark on
        // it is another character to Swift, and still a dash to `ssh`.
        guard text.utf8.first != UInt8(ascii: "-") else {
            throw .startsWithDash
        }

        let hasBlankOrControlCharacter = text.unicodeScalars.contains { scalar in
            scalar.properties.isWhitespace || scalar.properties.generalCategory == .control
        }

        guard !hasBlankOrControlCharacter else {
            throw .hasBlankOrControlCharacter
        }

        self.text = text
    }
}
