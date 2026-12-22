//
//  Wait.swift
//  SidebarOutlineTests
//

import Testing

/// Waits until something is so, for at most a thousand turns of the main thread. Not for so
/// many seconds: another test may have the main thread all that time.
func wait(until isSo: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    for _ in 0..<1000 where !isSo() {
        try await Task.sleep(for: .milliseconds(5))
    }

    try #require(isSo(), sourceLocation: sourceLocation)
}
