//
//  RemoteMachinesField.swift
//  Hangar
//

/// The name of a field in `remotes.json`, known to Hangar or not. A field that is not
/// known has to be found too, to be told, which a list of the known names could not do.
nonisolated struct RemoteMachinesField: CodingKey, Hashable, Sendable {
    static let machines = RemoteMachinesField(stringValue: "machines")
    static let name = RemoteMachinesField(stringValue: "name")
    static let destination = RemoteMachinesField(stringValue: "destination")
    static let enabled = RemoteMachinesField(stringValue: "enabled")
    static let kind = RemoteMachinesField(stringValue: "kind")

    let stringValue: String

    var intValue: Int? { nil }

    init(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        nil
    }

    /// The names among `fields` that are not `known`, in alphabetical order: a decoder
    /// hands the fields of an object over in no order of its own.
    static func unknown(among fields: [RemoteMachinesField], known: Set<RemoteMachinesField>) -> [String] {
        fields.filter { !known.contains($0) }.map(\.stringValue).sorted()
    }
}
