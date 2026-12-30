//
//  SystemNetworkWatch.swift
//  ZuttoEngine
//

internal import Network

/// The phone's network as the system says it: each path that is another than the one
/// before is a change, as from Wi-Fi to mobile data, or a network that came back.
final class SystemNetworkWatch: NetworkWatching {
    var onChange: () -> Void = {}
    var onOffline: (Bool) -> Void = { _ in }

    private let monitor = NWPathMonitor()

    /// The path the system said last.
    private var path: NWPath?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.took(path)
            }
        }

        monitor.start(queue: .global(qos: .utility))
    }

    isolated deinit {
        monitor.cancel()
    }

    /// The first path is the network as it is, and no change.
    private func took(_ next: NWPath) {
        let wasOffline = path.map { $0.status == .unsatisfied }

        defer {
            path = next
        }

        if (next.status == .unsatisfied) != wasOffline {
            onOffline(next.status == .unsatisfied)
        }

        guard let path, path != next else {
            return
        }

        onChange()
    }
}
