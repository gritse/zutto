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
    /// The name of a field, known to Hangar or not. A field that is not known has to
    /// be found too, to be told, which a list of the known names could not do.
    nonisolated struct Field: CodingKey, Hashable, Sendable {
        static let machines = Field(stringValue: "machines")
        static let name = Field(stringValue: "name")
        static let destination = Field(stringValue: "destination")
        static let enabled = Field(stringValue: "enabled")

        let stringValue: String

        var intValue: Int? { nil }

        init(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            nil
        }

        /// The names among `fields` that are not `known`, in alphabetical order: a
        /// decoder hands the fields of an object over in no order of its own.
        static func unknown(among fields: [Field], known: Set<Field>) -> [String] {
            fields.filter { !known.contains($0) }.map(\.stringValue).sorted()
        }
    }

    /// Every entry of the list, in the order they are written. With no list in the
    /// file there is none.
    let entries: [RemoteMachineEntry]

    /// The fields at the top of the file that Hangar does not know, in alphabetical order.
    let unknownFields: [String]

    /// Throws when the top of the file is not an object, or `machines` in it is not a list.
    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Field.self)

        unknownFields = Field.unknown(among: fields.allKeys, known: [.machines])

        guard fields.contains(.machines) else {
            entries = []

            return
        }

        entries = try fields.decode([RemoteMachineEntry].self, forKey: .machines)
    }
}
