//
//  SessionID+Samples.swift
//  Zutto
//

// Ready-made sessions for previews and tests. Not inside `#if DEBUG`: previews are
// compiled in release builds too.

import Foundation
import ZuttoRelay

nonisolated extension SessionID {
    /// The session of a tab of a sample: a UUID made from the tab's id, of the tests'
    /// build.
    static func sample(_ tab: WorkspaceTab.ID) -> SessionID {
        let text = String(format: "8F3A1C02-0000-4000-8000-%06d%06d", tab.workspace, tab.number)

        return SessionID(build: .tests, uuid: UUID(uuidString: text) ?? UUID())
    }
}
