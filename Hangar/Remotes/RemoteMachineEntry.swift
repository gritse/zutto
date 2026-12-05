//
//  RemoteMachineEntry.swift
//  Hangar
//

/// One entry of the list in `remotes.json` as it is written: what its fields say, or
/// why it is no machine. Only the kind of each value is checked here, not what it says.
///
/// Reading one never throws. An entry that cannot be read says so in `failure`: an
/// error thrown in the middle of a list leaves the list at the same entry, and whoever
/// read on from there would read that entry for ever.
nonisolated struct RemoteMachineEntry: Decodable, Equatable, Sendable {
    private(set) var name = ""
    private(set) var destination = ""
    private(set) var isEnabled = true

    /// The fields of the entry that Hangar does not know, in alphabetical order.
    private(set) var unknownFields: [String] = []

    /// Why the entry is no machine, worded to follow "which", or `nil` when its fields
    /// could be read.
    private(set) var failure: String?

    init(from decoder: any Decoder) {
        typealias Field = RemoteMachinesFile.Field

        guard let fields = try? decoder.container(keyedBy: Field.self) else {
            failure = "is not an object"

            return
        }

        unknownFields = Field.unknown(among: fields.allKeys, known: [.name, .destination, .enabled])

        guard fields.contains(.name) else {
            failure = "has no name"

            return
        }

        guard let name = try? fields.decode(String.self, forKey: .name) else {
            failure = "has a name that is not text"

            return
        }

        guard fields.contains(.destination) else {
            failure = "has no destination"

            return
        }

        guard let destination = try? fields.decode(String.self, forKey: .destination) else {
            failure = "has a destination that is not text"

            return
        }

        self.name = name
        self.destination = destination

        // A machine that does not say is in use.
        guard fields.contains(.enabled) else {
            return
        }

        guard let isEnabled = try? fields.decode(Bool.self, forKey: .enabled) else {
            failure = "has an \"enabled\" that is neither true nor false"

            return
        }

        self.isEnabled = isEnabled
    }
}
