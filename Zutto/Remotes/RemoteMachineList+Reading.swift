//
//  RemoteMachineList+Reading.swift
//  Zutto
//

import Foundation

nonisolated extension RemoteMachineList {
    /// The bytes that are blanks to JSON. A file of nothing else lists no machines.
    private static let blanks: Set<UInt8> = [UInt8(ascii: " "), UInt8(ascii: "\t"), UInt8(ascii: "\n"), UInt8(ascii: "\r")]

    /// The mark some editors put at the start of a file in UTF-8. The decoder reads
    /// past it, and a file of nothing but the mark and blanks lists no machines either.
    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// The machines `remotes.json` holds, and what was left out.
    init(json: Data) throws(RemoteMachinesError) {
        self = try Self.read(json: json).list
    }

    /// Reads what `remotes.json` holds. It opens no file: the loader does that.
    ///
    /// A machine that cannot be read, or cannot be taken, is left out and told in
    /// `problems`, and the others are still read: one mistake does not take every
    /// machine away. Of two machines with one name the first is kept, because a
    /// machine is known by its name, compared as written. A field Zutto does not know
    /// is told and otherwise ignored, so that a file written for a newer Zutto still
    /// reads. The content is JSON as Foundation reads it: no comments.
    ///
    /// - Returns: The list, and which entry of the file each machine in it is, counted
    ///   from 0.
    /// - Throws: `unreadable` when the content is not JSON, its top is not an object,
    ///   or `machines` in it is not a list. No machine is read then.
    static func read(json: Data) throws(RemoteMachinesError) -> (list: RemoteMachineList, places: [Int]) {
        var list = RemoteMachineList()
        var places: [Int] = []

        let content = json.starts(with: byteOrderMark) ? json.dropFirst(byteOrderMark.count) : json

        guard !content.allSatisfy(blanks.contains) else {
            return (list, places)
        }

        let file: RemoteMachinesFile

        do {
            file = try JSONDecoder().decode(RemoteMachinesFile.self, from: json)
        } catch let error as DecodingError {
            throw .unreadable(reason: reason(of: error))
        } catch {
            throw .unreadable(reason: error.localizedDescription)
        }

        list.problems = file.unknownFields.map { .unknownField($0, position: nil) }

        for (index, entry) in file.entries.enumerated() {
            let count = list.machines.count

            list.add(entry, at: index + 1)

            if list.machines.count > count {
                places.append(index)
            }
        }

        return (list, places)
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

            machines.append(RemoteMachine(name: name, destination: destination, isEnabled: entry.isEnabled, kind: entry.kind))
        } catch {
            problems.append(.badDestination(machine: name, error))
        }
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
