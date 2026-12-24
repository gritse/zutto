//
//  AppCommit.swift
//  Zutto
//

import Foundation

/// The commit an app was built from, as the build wrote it into the app (`commit.sh`):
/// its short name, and whether the files of the checkout said something else than the
/// commit does, a changed file or one that git does not follow yet and does not ignore.
nonisolated struct AppCommit: Equatable, Sendable {
    /// What the build writes after the name of a commit whose checkout had changes.
    static let changedMark: Character = "+"

    /// How long a commit's name is, at least and at most: a short one, or a whole one.
    static let nameLengths = 7...40

    /// The commit's short name, in lowercase hexadecimal.
    let name: String

    /// Whether the checkout had changes when the app was built, a file git follows that
    /// was changed or one it does not follow yet and does not ignore: the app is then not
    /// what the commit says.
    let hasChanges: Bool

    init(name: String, hasChanges: Bool = false) {
        self.name = name
        self.hasChanges = hasChanges
    }

    /// The commit a build wrote as this text: its name, with `+` after it for a checkout
    /// with changes, and blanks around it left out.
    ///
    /// - Returns: `nil` for a text that names no commit, as an empty one from a build
    ///   outside a checkout.
    init?(written text: String) {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasChanges = name.last == Self.changedMark

        if hasChanges {
            name.removeLast()
        }

        guard Self.nameLengths.contains(name.count), name.allSatisfy(Self.isHexadecimal) else {
            return nil
        }

        self.init(name: name, hasChanges: hasChanges)
    }

    /// Whether a character is a digit of a commit's name.
    private static func isHexadecimal(_ character: Character) -> Bool {
        character.isASCII && character.isHexDigit && !character.isUppercase
    }
}
