//
//  SessionID+Saved.swift
//  Hangar
//

import Foundation
import HangarRelay

// Both directions between a tab's session in the state and the one kept between
// launches.

nonisolated extension SessionID {
    /// The session as it is kept between launches.
    var saved: SavedSession {
        SavedSession(id: uuid.uuidString, folder: build.folder)
    }

    /// A saved session as it goes back into the state.
    ///
    /// - Returns: `nil` for an id that is not a UUID, and for a folder that is not
    ///   one an app keeps sessions in. A tab that was saved with such a session comes
    ///   back as one without.
    init?(saved: SavedSession) {
        guard let uuid = UUID(uuidString: saved.id), let build = SessionBuild(folder: saved.folder), build != .tests else {
            return nil
        }

        self.init(build: build, uuid: uuid)
    }
}
