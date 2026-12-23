//
//  RemoteMachinesText.swift
//  Zutto
//

import Foundation

/// `remotes.json` as its bytes, for changing one machine in it. The file is the person's:
/// only the bytes of what changes are touched, and everything else stays as they wrote
/// it, also what Zutto does not know or left out.
///
/// The result is read as the list reads it. A file in which the change would do anything
/// else than it should is refused.
nonisolated struct RemoteMachinesText {
    /// The file with a change made in it, and what its entries are to be then: the bytes
    /// each had before, or `nil` for the one that is new or changed.
    nonisolated struct Edited {
        let bytes: [UInt8]
        let entries: [ArraySlice<UInt8>?]
    }

    let places: JSONPlaces

    /// The fields at the top of the file.
    let fields: [JSONPlaces.Field]

    /// The value of `machines`, or `nil` when the file has none.
    let list: Range<Int>?

    /// The entries of the list, those the reader leaves out among them.
    let entries: [Range<Int>]

    var bytes: [UInt8] { places.bytes }

    /// The mark some editors put at the start of a file in UTF-8.
    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// A file's bytes with the change made, or `nil` when it changes nothing.
    ///
    /// - Parameter data: What the file has, or `nil` when there is none.
    /// - Throws: Why the file cannot be read, or the change not be made in it.
    static func edited(_ data: Data?, by edit: RemotesEdit) throws(RemoteMachinesError) -> Data? {
        let data = data ?? Data()
        let before = try RemoteMachineList.read(json: data)
        let machines = try edit.machines(from: before.list.machines)

        guard machines != before.list.machines else {
            return nil
        }

        let bytes = Array(data)
        let mark = bytes.starts(with: byteOrderMark) ? byteOrderMark : []
        let places = JSONPlaces(bytes: bytes)

        // A file that says nothing yet is written whole.
        if case .add(let machine) = edit, places.pastBlanks(from: mark.count) == bytes.count {
            return Data(mark + wholeFile(with: machine))
        }

        let text = try RemoteMachinesText(places, from: mark.count)

        if case .add(let machine) = edit, text.fields.isEmpty {
            return Data(mark + wholeFile(with: machine))
        }

        let edited = try text.edited(by: edit, places: before.places, machines: before.list.machines)

        guard edited.isRead(as: machines, from: mark.count) else {
            throw .cannotEdit
        }

        return Data(edited.bytes)
    }

    /// - Parameter start: Where the text begins, after a byte order mark.
    init(_ places: JSONPlaces, from start: Int) throws(RemoteMachinesError) {
        guard String(validating: places.bytes, as: UTF8.self) != nil, let fields = places.fields(ofObjectAt: places.pastBlanks(from: start)) else {
            throw .cannotEdit
        }

        self.places = places
        self.fields = fields
        list = try places.field(.machines, among: fields)?.value

        guard let list else {
            entries = []

            return
        }

        guard let entries = places.items(ofListAt: list.lowerBound) else {
            throw .cannotEdit
        }

        self.entries = entries
    }

    /// - Parameters:
    ///   - places: Which entry of the list each machine is.
    ///   - machines: The machines as they were read.
    private func edited(by edit: RemotesEdit, places: [Int], machines: [RemoteMachine]) throws(RemoteMachinesError) -> Edited {
        func entry(of id: RemoteMachine.ID) throws(RemoteMachinesError) -> (index: Int, machine: RemoteMachine) {
            guard let place = machines.firstIndex(where: { $0.id == id }), entries.indices.contains(places[place]) else {
                throw .cannotEdit
            }

            return (places[place], machines[place])
        }

        switch edit {
        case .add(let machine):
            return adding(machine)

        case .change(let id, let change):
            let entry = try entry(of: id)

            return try changing(entry.index, from: entry.machine, to: entry.machine.changed(by: change))

        case .remove(let id):
            return removing(try entry(of: id).index)

        case .move(let id, let place):
            return moving(try entry(of: id).index, to: place.target(at: try entry(of: place.other).index))
        }
    }
}

nonisolated extension RemoteMachinesText.Edited {
    /// Whether the file reads as these machines, and every entry but the one the change is
    /// about has the bytes it had.
    fileprivate func isRead(as machines: [RemoteMachine], from start: Int) -> Bool {
        guard let read = try? RemoteMachineList.read(json: Data(bytes)).list, read.machines == machines,
              let text = try? RemoteMachinesText(JSONPlaces(bytes: bytes), from: start), text.entries.count == entries.count else {
            return false
        }

        return zip(text.entries, entries).allSatisfy { place, before in
            before.map { $0 == bytes[place] } ?? true
        }
    }
}

nonisolated extension JSONPlaces {
    /// The field of this name, or `nil` when there is none. Keys are compared as they are
    /// written, so one spelled with escapes could be the one looked for and is refused.
    func field(_ name: RemoteMachinesField, among fields: [Field]) throws(RemoteMachinesError) -> Field? {
        guard !fields.contains(where: { bytes[$0.key].contains(UInt8(ascii: "\\")) }) else {
            throw .cannotEdit
        }

        let found = fields.filter { bytes[$0.key].elementsEqual("\"\(name.stringValue)\"".utf8) }

        guard found.count <= 1 else {
            throw .unwritable(reason: String(localized: "It says “\(name.stringValue)” twice in one place. Take one of them out in a text editor, then choose Reload Configuration."))
        }

        return found.first
    }
}
