//
//  ProgramStatus+Catalog.swift
//  Zutto
//

import ZuttoProtocol

nonisolated extension ProgramStatus {
    /// The status in what a catalog's agent tells of a session (`CatalogProgramStatus`),
    /// or `nil` when no program reports one. It reads the records as the session side
    /// tells them to a window (`ProgramStatus+Relay.swift`); a state this build does
    /// not know is left out.
    public init?(_ records: [CatalogProgramStatus]) {
        let known = records.compactMap { record in
            RelayProgramStatus.State(rawValue: record.state).map { RelayProgramStatus(id: record.id, state: $0, app: record.app) }
        }

        self.init(known)
    }
}
