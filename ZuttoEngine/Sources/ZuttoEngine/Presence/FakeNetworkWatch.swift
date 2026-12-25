//
//  FakeNetworkWatch.swift
//  ZuttoEngine
//

/// A network that changes when a test says, and otherwise never.
final class FakeNetworkWatch: NetworkWatching {
    var onChange: () -> Void = {}

    /// Plays a change of the network.
    func change() {
        onChange()
    }
}
