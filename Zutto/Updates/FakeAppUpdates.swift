//
//  FakeAppUpdates.swift
//  Zutto
//

/// Stands in for the updater in tests, in previews and in the app while it hosts the
/// unit tests: it starts nothing, asks no network, and records what it was asked.
final class FakeAppUpdates: AppUpdating {
    enum Call: Equatable {
        case apply(UpdateSettings)
        case check
    }

    var onCanCheck: (Bool) -> Void = { _ in }

    /// Everything it was asked, in order.
    private(set) var calls: [Call] = []

    func apply(_ settings: UpdateSettings) {
        calls.append(.apply(settings))
    }

    func checkForUpdates() {
        calls.append(.check)
    }

    /// Says whether a check can be asked for now, as the updater would.
    func say(canCheck: Bool) {
        onCanCheck(canCheck)
    }
}
