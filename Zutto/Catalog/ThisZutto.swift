//
//  ThisZutto.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// This run of the app, as its windows name it to a session in their `hello`
/// (`WireHello.zutto`): a session's agent tells whose window shows the session, and
/// the window tells its own from another Zutto's by it (`CatalogState.zutto`).
nonisolated enum ThisZutto {
    /// New at each launch: a window of an earlier run is another's.
    static let id = UUID().uuidString
}

nonisolated extension CatalogState {
    /// How many tries after a wake wait two seconds at most: for the first half minute
    /// or so the person waits in front of the Mac for its network.
    private static let macsQuickTries = 12

    /// The catalogs a window of this run of the app mirrors.
    init(machines: [CatalogMachine: MachineCatalog] = [:]) {
        self.init(machines: machines, zutto: ThisZutto.id, quickTriesAfterWake: Self.macsQuickTries)
    }
}

nonisolated extension WireHello {
    /// What a window of this run of the app says of itself. It takes as many pictures
    /// after a paint as a session sends.
    static let thisZutto = current.naming(zutto: ThisZutto.id, keepingOthers: false).taking(pictureBytes: mostPictureBytes)

    /// What a window of this run says when it attaches a catalog's tab by itself: it
    /// takes the session from nobody else's window (`keepsOthers`). Only the person's
    /// Take Back says `thisZutto`.
    static let thisZuttoKeepingOthers = current.naming(zutto: ThisZutto.id, keepingOthers: true).taking(pictureBytes: mostPictureBytes)
}
