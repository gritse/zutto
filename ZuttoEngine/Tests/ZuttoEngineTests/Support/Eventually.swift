//
//  Eventually.swift
//  ZuttoEngineTests
//

/// Waits until something holds on the main actor, letting what is under way go on
/// meanwhile. The limit is far above what anything here takes: all suites begin at once, and
/// on a busy Mac what takes milliseconds alone took more than five seconds then.
///
/// - Returns: Whether it held within the limit.
@MainActor
func eventually(within limit: Duration = .seconds(20), _ holds: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit

    while !holds() {
        if ContinuousClock.now >= end {
            return false
        }

        try? await Task.sleep(for: .milliseconds(2))
    }

    return true
}
