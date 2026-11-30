//
//  WaitUntil.swift
//  HangarTests
//

/// Waits until `condition` holds, looking again every few milliseconds. It gives up
/// after `timeout`, so a test that waits for what never happens fails on its next
/// expectation and does not hang.
@MainActor
func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async {
    let deadline = ContinuousClock.now + timeout

    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(5))
    }
}
