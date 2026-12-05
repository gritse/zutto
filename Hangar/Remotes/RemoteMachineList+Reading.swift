//
//  RemoteMachineList+Reading.swift
//  Hangar
//

import Foundation

nonisolated extension RemoteMachineList {
    /// The bytes that are blanks to JSON. A file of nothing else lists no machines.
    private static let blanks: Set<UInt8> = [UInt8(ascii: " "), UInt8(ascii: "\t"), UInt8(ascii: "\n"), UInt8(ascii: "\r")]

    /// The mark some editors put at the start of a file in UTF-8. The decoder reads
    /// past it, and a file of nothing but the mark and blanks lists no machines either.
    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// The kinds of character that would break the one line a name is shown and logged on.
    private static let lineBreaking: Set<Unicode.GeneralCategory> = [.control, .lineSeparator, .paragraphSeparator]

    /// Reads what `remotes.json` holds. It opens no file: the loader does that.
    ///
    /// A machine that cannot be read, or cannot be taken, is left out and told in
    /// `problems`, and the others are still read: one mistake does not take every
    /// machine away. Of two machines with one name the first is kept, because a
    /// machine is known by its name, compared as written. A field Hangar does not know
    /// is told and otherwise ignored, so that a file written for a newer Hangar still
    /// reads. The content is JSON as Foundation reads it: no comments.
    ///
    /// - Throws: `unreadable` when the content is not JSON, its top is not an object,
    ///   or `machines` in it is not a list. No machine is read then.
    init(json: Data) throws(RemoteMachinesError) {
        self.init()

        let content = json.starts(with: Self.byteOrderMark) ? json.dropFirst(Self.byteOrderMark.count) : json

        guard !content.allSatisfy(Self.blanks.contains) else {
            return
        }

        let file: RemoteMachinesFile

        do {
            file = try JSONDecoder().decode(RemoteMachinesFile.self, from: json)
        } catch let error as DecodingError {
            throw .unreadable(reason: Self.reason(of: error))
        } catch {
            throw .unreadable(reason: error.localizedDescription)
        }

        problems = file.unknownFields.map { .unknownField($0, position: nil) }

        for (index, entry) in file.entries.enumerated() {
            add(entry, at: index + 1)
        }
    }

    /// Takes an entry of the list as a machine, or tells why it is left out.
    ///
    /// - Parameter position: Which entry of the list it is, counted from 1.
    private mutating func add(_ entry: RemoteMachineEntry, at position: Int) {
        problems += entry.unknownFields.map { .unknownField($0, position: position) }

        if let failure = entry.failure {
            problems.append(.unreadableEntry(position: position, reason: failure))

            return
        }

        let name = Self.name(from: entry.name)

        if let rejection = Self.rejection(ofName: name) {
            problems.append(.unreadableEntry(position: position, reason: rejection))

            return
        }

        guard !machines.contains(where: { $0.name == name }) else {
            problems.append(.duplicateName(name))

            return
        }

        do {
            let destination = try RemoteDestination(entry.destination)

            machines.append(RemoteMachine(name: name, destination: destination, isEnabled: entry.isEnabled))
        } catch {
            problems.append(.badDestination(machine: name, error))
        }
    }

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
    private static func name(from written: String) -> String {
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
    private static func rejection(ofName name: String) -> RemoteMachineEntry.Rejection? {
        guard name.unicodeScalars.contains(where: showsSomething) else {
            return .emptyName
        }

        guard !name.unicodeScalars.contains(where: { lineBreaking.contains($0.properties.generalCategory) }) else {
            return .badCharacterInName
        }

        return nil
    }

    /// Why the content could not be decoded, in words. What the decoder says about the
    /// place is in the error's context, and for content that is not JSON the line and
    /// the column are in the error underneath. The error's own description says neither.
    private static func reason(of error: DecodingError) -> String {
        let context: DecodingError.Context

        switch error {
        case .dataCorrupted(let found):
            context = found

        case .keyNotFound(_, let found), .typeMismatch(_, let found), .valueNotFound(_, let found):
            context = found

        @unknown default:
            return error.localizedDescription
        }

        var parts = context.codingPath.map { "In \"\($0.stringValue)\":" }

        parts.append(context.debugDescription)

        if let underlying = context.underlyingError as NSError?,
           let detail = underlying.userInfo[NSDebugDescriptionErrorKey] as? String {
            parts.append(detail)
        }

        return parts.joined(separator: " ")
    }
}
