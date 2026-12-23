//
//  RemoteMachinesText+Editing.swift
//  Zutto
//

import Foundation

// Making one change in the bytes of `remotes.json`.

nonisolated extension RemoteMachinesText {
    /// The fields of the entry that differ get their new value where they stand, and one
    /// the entry does not have goes after its last. Nothing is taken out.
    func changing(_ index: Int, from old: RemoteMachine, to new: RemoteMachine) throws(RemoteMachinesError) -> Edited {
        guard let list else {
            throw .cannotEdit
        }

        let fields = try Self.fields(ofObjectAt: list.entries[index].lowerBound, in: places, of: old.id)

        guard let last = fields.last else {
            throw .cannotEdit
        }

        var changes: [(place: Range<Int>, text: [UInt8])] = []
        var added: [UInt8] = []

        for (field, value) in Self.values(of: new) where !Self.values(of: old).contains(where: { $0 == (field, value) }) {
            if let written = try Self.field(field, among: fields, in: places) {
                changes.append((written.value, Array(value.utf8)))
            } else {
                added += separator(before: last) + Array(Self.key(field).utf8)
                added += bytes[last.key.upperBound..<last.value.lowerBound] + Array(value.utf8)
            }
        }

        changes.append((last.value.upperBound..<last.value.upperBound, added))

        var edited = bytes

        for change in changes.sorted(by: { $0.place.lowerBound > $1.place.lowerBound }) {
            edited.replaceSubrange(change.place, with: change.text)
        }

        return Edited(bytes: edited, entries: list.entries.indices.map { $0 == index ? nil : bytes[list.entries[$0]] })
    }

    /// The entry goes with one comma: the one after it, or before the last entry.
    func removing(_ index: Int) throws(RemoteMachinesError) -> Edited {
        guard let list else {
            throw .cannotEdit
        }

        let entries = list.entries
        let gone: Range<Int>

        if index + 1 < entries.count {
            gone = entries[index].lowerBound..<entries[index + 1].lowerBound
        } else if index > 0 {
            gone = entries[index - 1].upperBound..<entries[index].upperBound
        } else {
            gone = list.value.lowerBound + 1..<list.value.upperBound - 1
        }

        var edited = bytes

        edited.removeSubrange(gone)

        return Edited(bytes: edited, entries: entries.indices.filter { $0 != index }.map { bytes[entries[$0]] })
    }

    /// The entries change places. The commas and blanks between them stay where they are.
    ///
    /// - Parameter target: The entry it goes before, or `nil` for the end.
    func moving(_ index: Int, before target: Int?) throws(RemoteMachinesError) -> Edited {
        guard let list else {
            throw .cannotEdit
        }

        var order = list.entries.indices.filter { $0 != index }

        order.insert(index, at: order.firstIndex { $0 == target } ?? order.endIndex)

        var edited: [UInt8] = []
        var end = 0

        for (place, entry) in zip(list.entries, order) {
            edited += bytes[end..<place.lowerBound] + bytes[list.entries[entry]]
            end = place.upperBound
        }

        return Edited(bytes: edited + bytes[end...], entries: order.map { bytes[list.entries[$0]] })
    }

    /// The machine goes after the last entry, set as that one is, or into a list of its own
    /// after the last field.
    func adding(_ machine: RemoteMachine) throws(RemoteMachinesError) -> Edited {
        var edited = bytes

        guard let list else {
            guard let last = fields.last else {
                throw .cannotEdit
            }

            edited.insert(contentsOf: separator(before: last) + Self.listField(of: machine, lineBreak: lineBreak), at: last.value.upperBound)

            return Edited(bytes: edited, entries: [nil])
        }

        if let last = list.entries.last {
            // The bracket the list opens with, or the comma after the entry before.
            let before = list.entries.dropLast().last.map { places.pastBlanks(from: $0.upperBound) } ?? list.value.lowerBound

            edited.insert(contentsOf: [UInt8(ascii: ",")] + bytes[before + 1..<last.lowerBound] + entry(for: machine, like: last), at: last.upperBound)
        } else {
            edited.replaceSubrange(list.value, with: Self.list(of: machine, lineBreak: lineBreak))
        }

        return Edited(bytes: edited, entries: list.entries.map { bytes[$0] } + [nil])
    }

    // MARK: What stands around

    /// The comma that sets another field after this one, with the blanks that stand before
    /// this one.
    private func separator(before field: JSONPlaces.Field) -> [UInt8] {
        [UInt8(ascii: ",")] + blanks(before: field.key.lowerBound)
    }

    private func blanks(before place: Int) -> ArraySlice<UInt8> {
        var start = place

        while start > 0, places.pastBlanks(from: start - 1) == place {
            start -= 1
        }

        return bytes[start..<place]
    }

    private var lineBreak: String {
        bytes.contains(UInt8(ascii: "\r")) ? "\r\n" : "\n"
    }

    /// A machine's entry: on lines of its own when the other is, and otherwise on one.
    private func entry(for machine: RemoteMachine, like other: Range<Int>) -> [UInt8] {
        let fields = (try? places.fields(ofObjectAt: other.lowerBound)) ?? []

        guard let first = fields.first, blanks(before: first.key.lowerBound).contains(UInt8(ascii: "\n")) else {
            return Array(Self.entry(for: machine).utf8)
        }

        let before = String(decoding: blanks(before: first.key.lowerBound), as: UTF8.self)
        let colon = String(decoding: bytes[first.key.upperBound..<first.value.lowerBound], as: UTF8.self)
        let after = String(decoding: blanks(before: other.upperBound - 1), as: UTF8.self)

        return Array(Self.entry(for: machine, before: before, colon: colon, after: after).utf8)
    }
}
