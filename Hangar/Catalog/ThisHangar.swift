//
//  ThisHangar.swift
//  Hangar
//

import Foundation
import HangarRelay

/// This run of the app, as its windows name it to a session in their `hello`
/// (`WireHello.hangar`): a session's agent tells whose window shows the session, and
/// the window tells its own from another Hangar's by it (`CatalogState.hangar`).
nonisolated enum ThisHangar {
    /// New at each launch: a window of an earlier run is another's.
    static let id = UUID().uuidString
}

nonisolated extension WireHello {
    /// What a window of this run of the app says of itself.
    static let thisHangar = current.naming(hangar: ThisHangar.id)

    /// What a window of this run says when it attaches a catalog's tab by itself: it
    /// takes the session from nobody else's window (`keepsOthers`). Only the person's
    /// Take Back says `thisHangar`.
    static let thisHangarKeepingOthers = current.naming(hangar: ThisHangar.id, keepingOthers: true)
}
