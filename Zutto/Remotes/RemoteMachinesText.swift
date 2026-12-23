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

        // Foundation reads UTF-16 and UTF-32 too, whose zero bytes no JSON in UTF-8 has.
        guard String(validating: data, as: UTF8.self) != nil, !data.contains(0) else {
            throw .unwritable(reason: String(localized: "It is not saved as UTF-8. Save it as UTF-8 with a text editor, and the change can be made."))
        }

        let before = try RemoteMachineList.read(json: data)
        let machines = try edit.machines(from: before.list.machines)

        guard machines != before.list.machines else {
            return nil
        }

        let edited = try edited(JSONPlaces(bytes: Array(data)), by: edit, places: before.places, machines: before.list.machines)

        guard edited.isRead(as: machines) else {
            // The other machine of that name takes its place in the list.
            if let id = edit.machine, before.list.problems.contains(.duplicateName(id)) {
                throw .unwritable(reason: String(localized: "It lists more than one machine named “\(id)”. Keep only one of them, with a text editor, and the change can be made."))
            }

            throw .cannotEdit
        }

        return Data(edited.bytes)
    }

    /// The change made, before the result is read back.
    private static func edited(
        _ file: JSONPlaces,
        by edit: RemotesEdit,
        places: [Int],
        machines: [RemoteMachine]
    ) throws(RemoteMachinesError) -> Edited {
        let text = file.isBlank ? nil : try RemoteMachinesText(file)

        if let text, !text.fields.isEmpty {
            return try text.edited(by: edit, places: places, machines: machines)
        }

        // A file that says nothing yet is written whole.
        guard case .add(let machine) = edit else {
            throw .cannotEdit
        }

        return Edited(bytes: file.bytes[..<file.start] + wholeFile(with: machine), entries: [nil])
    }

    init(_ places: JSONPlaces) throws(RemoteMachinesError) {
        let start = places.pastBlanks(from: places.start)

        let fields = try Self.fields(ofObjectAt: start, in: places)

        self.places = places
        self.fields = fields

        guard let value = try Self.field(.machines, among: fields, in: places)?.value else {
            list = nil

            return
        }

        do {
            list = List(value: value, entries: try places.items(ofListAt: value.lowerBound))
        } catch .commaAfterTheLast {
            throw .unwritable(reason: String(localized: "It has a comma after the last machine. Take the comma out with a text editor, and the change can be made."))
        } catch {
            throw .cannotEdit
        }
    }

    /// The fields of an object, or why the file cannot be changed.
    ///
    /// - Parameter machine: The machine the object is, or `nil` for the top of the file.
    static func fields(
        ofObjectAt start: Int,
        in places: JSONPlaces,
        of machine: RemoteMachine.ID? = nil
    ) throws(RemoteMachinesError) -> [JSONPlaces.Field] {
        do {
            return try places.fields(ofObjectAt: start)
        } catch .commaAfterTheLast {
            throw .unwritable(reason: machine.map {
                String(localized: "It has a comma after the last field of “\($0)”. Take the comma out with a text editor, and the change can be made.")
            } ?? String(localized: "It has a comma after the last field. Take the comma out with a text editor, and the change can be made."))
        } catch {
            throw .cannotEdit
        }
    }

    /// The field of this name, or `nil` when there is none. Keys are compared as they are
    /// written, so one spelled with escapes could be the one looked for and is refused.
    static func field(
        _ name: RemoteMachinesField,
        among fields: [JSONPlaces.Field],
        in places: JSONPlaces
    ) throws(RemoteMachinesError) -> JSONPlaces.Field? {
        guard !fields.contains(where: { places.bytes[$0.key].contains(UInt8(ascii: "\\")) }) else {
            throw .unwritable(reason: String(localized: "The name of a field in it is spelled with a backslash. Write the name plainly with a text editor, and the change can be made."))
        }

        let found = fields.filter { places.bytes[$0.key].elementsEqual(key(name).utf8) }

        guard found.count <= 1 else {
            throw .unwritable(reason: String(localized: "It says “\(name.stringValue)” twice in one place. Take one of them out with a text editor, and the change can be made."))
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
