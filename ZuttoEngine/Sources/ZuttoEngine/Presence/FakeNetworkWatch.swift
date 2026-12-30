//
//  FakeNetworkWatch.swift
//  ZuttoEngine
//

/// A network that changes when a test says, and otherwise never.
final class FakeNetworkWatch: NetworkWatching {
    var onChange: () -> Void = {}
    var onOffline: (Bool) -> Void = { _ in }

    /// Whether there is no network, which a test changes.
    var isOffline = false {
        didSet {
            onOffline(isOffline)
        }
    }

    /// Plays a change of the network.
    func change() {
        onChange()
    }
}
