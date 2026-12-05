//
//  RemoteMachinesFile.swift
//  Hangar
//

/// `remotes.json` as it is written, before what its machines say is checked: the
/// entries of its list, and the fields at its top that Hangar does not know.
///
/// Its top is an object, so that more can be written beside the list later, and the
/// machines are a list, because their order is the order they are shown in.
nonisolated struct RemoteMachinesFile: Decodable, Equatable, Sendable {
    /// Every entry of the list, in the order they are written. With no list in the
    /// file there is none.
    let entries: [RemoteMachineEntry]

    /// The fields at the top of the file that Hangar does not know, in alphabetical order.
    let unknownFields: [String]

    /// Throws when the top of the file is not an object, or `machines` in it is not a list.
    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: RemoteMachinesField.self)

        unknownFields = RemoteMachinesField.unknown(among: fields.allKeys, known: [.machines])

        guard fields.contains(.machines) else {
            entries = []

            return
        }

        entries = try fields.decode([RemoteMachineEntry].self, forKey: .machines)
    }
}
