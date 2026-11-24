//
//  OpenWindows.swift
//  Hangar
//

/// The stores of the windows that are open, so the app can ask all of them what is
/// still running before it quits.
final class OpenWindows {
    private var stores: [WorkspacesStore] = []

    func add(_ store: WorkspacesStore) {
        guard !stores.contains(where: { $0 === store }) else {
            return
        }

        stores.append(store)
    }

    func remove(_ store: WorkspacesStore) {
        stores.removeAll { $0 === store }
    }

    /// The names of the processes running in any open window.
    var runningProcessNames: [String] {
        stores.flatMap(\.runningProcessNames)
    }
}
