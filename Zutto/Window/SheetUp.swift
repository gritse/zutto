//
//  SheetUp.swift
//  Zutto
//

/// Which sheet or alert the window had up at the end of the last action.
///
/// It compares equal to any other, as `RecentSelections` does: it changes only at the end
/// of an action that gave a sheet something to show or took it away, which the state's
/// comparison sees, so nothing that is drawn or tested misses a change of it.
nonisolated struct SheetUp: Equatable, Sendable {
    var sheet: WindowSheet?

    static func == (_: SheetUp, _: SheetUp) -> Bool {
        true
    }
}
