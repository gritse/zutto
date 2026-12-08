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
    /// Why an entry of the list is no machine.
    nonisolated enum Rejection: Equatable, Sendable {
        /// It is a text, a number or a list, and not an object with fields.
        case notAnObject

        case noName
        case nameNotText
        case noDestination
        case destinationNotText

        /// Its `enabled` is neither `true` nor `false`.
        case enabledNotBool

        /// Its `kind` is not text.
        case kindNotText

        /// Its `kind` is text that names no kind Hangar knows.
        case unknownKind(String)

        /// Its name shows nothing: it is made of blanks, of characters that only
        /// join or mark others, or of fillers.
        case emptyName

        /// Its name has a line break or a control character in it, which would break
        /// the one line a name is shown and logged on.
        case badCharacterInName
    }

    private(set) var name = ""
    private(set) var destination = ""
    private(set) var isEnabled = true
    private(set) var kind = RemoteMachineKind.linux

    /// The fields of the entry that Hangar does not know, in alphabetical order.
    private(set) var unknownFields: [String] = []

    /// Why the entry is no machine, or `nil` when its fields could be read. What its
    /// name and its destination say is checked by whoever takes the entry.
    private(set) var failure: Rejection?

    init(from decoder: any Decoder) {
        guard let fields = try? decoder.container(keyedBy: RemoteMachinesField.self) else {
            failure = .notAnObject

            return
        }

        unknownFields = RemoteMachinesField.unknown(among: fields.allKeys, known: [.name, .destination, .enabled, .kind])

        guard fields.contains(.name) else {
            failure = .noName

            return
        }

        guard let name = try? fields.decode(String.self, forKey: .name) else {
            failure = .nameNotText

            return
        }

        guard fields.contains(.destination) else {
            failure = .noDestination

            return
        }

        guard let destination = try? fields.decode(String.self, forKey: .destination) else {
            failure = .destinationNotText

            return
        }

        self.name = name
        self.destination = destination

        // A machine that does not say is in use.
        if fields.contains(.enabled) {
            guard let isEnabled = try? fields.decode(Bool.self, forKey: .enabled) else {
                failure = .enabledNotBool

                return
            }

            self.isEnabled = isEnabled
        }

        // A machine that does not say is one of Hangar's model for Linux.
        guard fields.contains(.kind) else {
            return
        }

        guard let text = try? fields.decode(String.self, forKey: .kind) else {
            failure = .kindNotText

            return
        }

        guard let kind = RemoteMachineKind(rawValue: text) else {
            failure = .unknownKind(text)

            return
        }

        self.kind = kind
    }
}
