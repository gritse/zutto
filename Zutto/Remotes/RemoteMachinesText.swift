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

    /// The value of `machines`, and the entries in it, those the reader leaves out among
    /// them.
    nonisolated struct List {
        let value: Range<Int>
        let entries: [Range<Int>]
    }

    let places: JSONPlaces

    /// The fields at the top of the file.
    let fields: [JSONPlaces.Field]

    /// The list of machines, or `nil` when the file has none.
    let list: List?

    var bytes: [UInt8] { places.bytes }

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

        let places = JSONPlaces(bytes: Array(data))

        let text = places.isBlank ? nil : try RemoteMachinesText(places)

        guard let text, !text.fields.isEmpty else {
            // A file that says nothing yet is written whole.
            guard case .add(let machine) = edit else {
                throw .cannotEdit
            }

            return Data(places.bytes[..<places.start] + wholeFile(with: machine))
        }

        let edited = try text.edited(by: edit, places: before.places, machines: before.list.machines)

        guard edited.isRead(as: machines) else {
            throw .cannotEdit
        }

        return Data(edited.bytes)
    }

    init(_ places: JSONPlaces) throws(RemoteMachinesError) {
        let start = places.pastBlanks(from: places.start)

        guard String(validating: places.bytes, as: UTF8.self) != nil, let fields = places.fields(ofObjectAt: start) else {
            throw .cannotEdit
        }

        self.places = places
        self.fields = fields

        guard let value = try Self.field(.machines, among: fields, in: places)?.value else {
            list = nil

            return
        }

        guard let entries = places.items(ofListAt: value.lowerBound) else {
            throw .cannotEdit
        }

        list = List(value: value, entries: entries)
    }

    /// The field of this name, or `nil` when there is none. Keys are compared as they are
    /// written, so one spelled with escapes could be the one looked for and is refused.
    static func field(
        _ name: RemoteMachinesField,
        among fields: [JSONPlaces.Field],
        in places: JSONPlaces
    ) throws(RemoteMachinesError) -> JSONPlaces.Field? {
        guard !fields.contains(where: { places.bytes[$0.key].contains(UInt8(ascii: "\\")) }) else {
            throw .cannotEdit
        }

        let found = fields.filter { places.bytes[$0.key].elementsEqual(key(name).utf8) }

        guard found.count <= 1 else {
            throw .unwritable(reason: String(localized: "It says “\(name.stringValue)” twice in one place. Take one of them out in a text editor, then choose Reload Configuration."))
        }

        return found.first
    }

    /// - Parameters:
    ///   - places: Which entry of the list each machine is.
    ///   - machines: The machines as they were read.
    private func edited(by edit: RemotesEdit, places: [Int], machines: [RemoteMachine]) throws(RemoteMachinesError) -> Edited {
        func entry(of id: RemoteMachine.ID) throws(RemoteMachinesError) -> (index: Int, machine: RemoteMachine) {
            guard let place = machines.firstIndex(id: id), let list, list.entries.indices.contains(places[place]) else {
                throw .cannotEdit
            }

            return (places[place], machines[place])
        }

        switch edit {
        case .add(let machine):
            return try adding(machine)

        case .change(let id, let change):
            let entry = try entry(of: id)

            return try changing(entry.index, from: entry.machine, to: entry.machine.changed(by: change))

        case .remove(let id):
            return try removing(try entry(of: id).index)

        case .move(let id, before: let target?):
            return try moving(try entry(of: id).index, before: try entry(of: target).index)

        case .move(let id, before: nil):
            return try moving(try entry(of: id).index, before: nil)
        }
    }
}

nonisolated extension RemoteMachinesText.Edited {
    /// Whether the file reads as these machines, and every entry but the one the change is
    /// about has the bytes it had.
    fileprivate func isRead(as machines: [RemoteMachine]) -> Bool {
        guard let read = try? RemoteMachineList(json: Data(bytes)), read.machines == machines,
              let list = try? RemoteMachinesText(JSONPlaces(bytes: bytes)).list, list.entries.count == entries.count else {
            return false
        }

        return zip(list.entries, entries).allSatisfy { place, before in
            before.map { $0 == bytes[place] } ?? true
        }
    }
}
