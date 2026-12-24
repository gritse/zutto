//
//  WireProgramStatus.swift
//  Zutto
//

/// One record of what programs report about themselves, as it is written in a message.
///
/// The state travels as its name, and not as one of the states this build knows: a
/// newer session may tell a state that is new. A record with such a state is left out
/// by the reader, and the message it came in is read all the same, as everything of
/// the protocol that is not known is skipped.
///
/// ```json
/// {"app":"claude","entered":{"done":1798113600000,"working":1798113000000},"id":"","state":"done"}
/// ```
///
/// `entered` says when each state of the record last began, by the states' names, in
/// whole milliseconds since 1970: a session says it to its watchers alone, and leaves
/// it out when it has no time. It is an object of whole numbers for good: a message
/// with anything else there cannot be read. A name that is not a state this build
/// knows and a time that is not after 1970 are left out by the reader.
nonisolated struct WireProgramStatus: Codable, Equatable, Sendable {
    var id: String
    var state: String
    var app: String?
    var entered: [String: Int]?

    private enum CodingKeys: String, CodingKey {
        case id, state, app, entered
    }

    /// What a message says of a record.
    init(_ record: RelayProgramStatus) {
        id = record.id
        state = record.state.rawValue
        app = record.app
        entered = record.enteredByName
    }

    /// The record again, or `nil` when its state is not one this build knows.
    var record: RelayProgramStatus? {
        guard let state = RelayProgramStatus.State(rawValue: state) else {
            return nil
        }

        return RelayProgramStatus(id: id, state: state, app: app, entered: RelayProgramStatus.entered(named: entered))
    }
}
