//
//  FakeLocalNetworkPrompt.swift
//  Hangar
//

/// Asks the system nothing, and counts how often it was told to.
final class FakeLocalNetworkPrompt: LocalNetworkAsking {
    private(set) var asks = 0

    func askOnce() {
        asks += 1
    }
}
