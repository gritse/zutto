//
//  Eventually.swift
//  ZuttoEngineTests
//

/// Waits until something holds on the main actor, letting what is under way go on
/// meanwhile.
///
/// - Returns: Whether it held within the limit.
@MainActor
func eventually(within limit: Duration = .seconds(5), _ holds: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit

    while !holds() {
        if ContinuousClock.now >= end {
            return false
        }

        try? await Task.sleep(for: .milliseconds(2))
    }

    return true
}
