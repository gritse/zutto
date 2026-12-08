//
//  LostRestarts.swift
//  Hangar Agent
//

/// The lost sessions an agent starts again at its start, one at a time
/// (`CatalogKeeper+Restarting.swift`): the task that does it, and what waits between
/// two of them, the clock's or a test's.
@MainActor
struct LostRestarts {
    /// The pause after a session started again.
    nonisolated static let spacing = Duration.milliseconds(300)

    /// The pause after one whose new shell was typed the line that brings its
    /// program back, which then starts and asks the system for what it needs.
    nonisolated static let resumeSpacing = Duration.milliseconds(1500)

    var task: Task<Void, Never>?

    /// How many times the keeper was asked to `end` sessions: a start under way
    /// meanwhile, whose holder the end ended, does not restart its session.
    var ends = 0

    var pause: @MainActor (Duration) async -> Void = { duration in
        try? await Task.sleep(for: duration)
    }

    /// Stops what is left of the queue: a start under way ends as it would.
    mutating func cancel() {
        task?.cancel()
        task = nil
    }
}
