//
//  LayoutSaveScheduling.swift
//  Hangar
//

/// Decides when a layout that changed is saved, so that several changes in quick
/// succession end in one save.
protocol LayoutSaveScheduling: AnyObject {
    /// The layout changed. `save` runs once, some time from now. Asked again before it
    /// ran, the newer `save` takes its place.
    func schedule(_ save: @escaping () -> Void)

    /// Drops the save that is waiting, without running it.
    func cancel()
}
