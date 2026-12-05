//
//  RemoteMachineList+Names.swift
//  Hangar
//

import Foundation

// What a machine's name is kept as, and which names a machine cannot have. A machine
// is known by its name, and the sidebar shows it: two names that look the same must
// not be two machines, and a name has to show something.

nonisolated extension RemoteMachineList {
    /// The kinds of character that would break the one line a name is shown and logged on.
    private static let lineBreaking: Set<Unicode.GeneralCategory> = [.control, .lineSeparator, .paragraphSeparator]

    /// The first and the last of the tags, the characters that spell out a region
    /// behind a flag. They are of the kind that shows nothing, and an emoji ends with one.
    private static let tags: ClosedRange<UInt32> = 0xE0020...0xE007F

    /// Characters that show nothing and are of a kind that says otherwise: the
    /// fillers of Korean writing, which are letters to the system.
    private static let fillers: Set<UInt32> = [0x115F, 0x1160, 0x3164, 0xFFA0]

    /// A machine's name as it is kept: what the person wrote, without the blanks
    /// around it and without what shows nothing at its start and its end.
    ///
    /// A machine is known by its name, and the sidebar shows it. Two names that look
    /// the same and differ by a character that shows nothing, a word joiner behind
    /// one of them or a direction mark in front, would be two machines that nobody
    /// can tell apart. So those characters are dropped at both ends, before the
    /// names are compared. Inside a name they stay, because an emoji can be made
    /// with one, and at the end the tags stay, because an emoji can end with one.
    static func name(from written: String) -> String {
        var scalars = Array(written.unicodeScalars)

        while let first = scalars.first, first.properties.isWhitespace || first.properties.generalCategory == .format {
            scalars.removeFirst()
        }

        while let last = scalars.last, last.properties.isWhitespace || isDroppedAtTheEnd(last) {
            scalars.removeLast()
        }

        var name = String.UnicodeScalarView()

        name.append(contentsOf: scalars)

        return String(name)
    }

    private static func isDroppedAtTheEnd(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.generalCategory == .format && !tags.contains(scalar.value)
    }

    /// Whether a character shows something by itself. A blank does not, and neither
    /// do the characters that only join or mark others, those that choose between
    /// two forms of the character before them, and the fillers.
    private static func showsSomething(_ scalar: Unicode.Scalar) -> Bool {
        let properties = scalar.properties

        return !properties.isWhitespace
            && properties.generalCategory != .format
            && !properties.isVariationSelector
            && !fillers.contains(scalar.value)
    }

    /// Why a name is not one a machine can have, or `nil` when it is one.
    ///
    /// A name has to show something. The characters that show nothing are not
    /// refused inside a name, because an emoji can be made with one.
    static func rejection(ofName name: String) -> RemoteMachineEntry.Rejection? {
        guard name.unicodeScalars.contains(where: showsSomething) else {
            return .emptyName
        }

        guard !name.unicodeScalars.contains(where: { lineBreaking.contains($0.properties.generalCategory) }) else {
            return .badCharacterInName
        }

        return nil
    }
}
