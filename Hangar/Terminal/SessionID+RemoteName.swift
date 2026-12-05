//
//  SessionID+RemoteName.swift
//  Hangar
//

import Foundation
import HangarRelay

nonisolated extension SessionID {
    /// What the session is asked for by on another machine, where the app cannot
    /// know a path: `hangar-debug-8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91`.
    ///
    /// The session program there keeps one folder for every session of a user. The
    /// build's name in front tells the builds' sessions apart in it, as the builds'
    /// folders do on this Mac. It is 43 to 49 letters, digits and dashes: a name the
    /// program takes (`SessionFolder.isName`), and one that needs no quoting in a
    /// line a shell reads.
    var remoteName: String {
        build.folder + "-" + uuid.uuidString
    }
}
