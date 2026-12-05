//
//  WireProgramStatus.swift
//  Hangar
//

/// One record of what programs report about themselves, as it is written in a message.
///
/// The state travels as its name, and not as one of the states this build knows: a
/// newer session may tell a state that is new. A record with such a state is left out
/// by the reader, and the message it came in is read all the same, as everything of
/// the protocol that is not known is skipped.
nonisolated struct WireProgramStatus: Codable, Equatable, Sendable {
    var id: String
    var state: String
    var app: String?

    private enum CodingKeys: String, CodingKey {
        case id, state, app
    }

    /// What a message says of a record.
    init(_ record: RelayProgramStatus) {
        id = record.id
        state = record.state.rawValue
        app = record.app
    }

    /// The record again, or `nil` when its state is not one this build knows.
    var record: RelayProgramStatus? {
        guard let state = RelayProgramStatus.State(rawValue: state) else {
            return nil
        }

        return RelayProgramStatus(id: id, state: state, app: app)
    }
}
