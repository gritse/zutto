//
//  TaskGate.swift
//  Hangar
//

/// Lets no more than a number of tasks do something at the same time: the others wait
/// their turn, in the order they came.
///
/// Nothing here can be cancelled: a task that waits is let in when its turn comes.
final class TaskGate {
    /// How many may be inside at once.
    let limit: Int

    /// How many are inside.
    private(set) var inside = 0

    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// How many wait for their turn.
    var waitingCount: Int {
        waiting.count
    }

    init(limit: Int) {
        self.limit = max(limit, 1)
    }

    /// Does the work once there is room for it, and makes room when it is done,
    /// also when it throws.
    func run<Result, Failure: Error>(_ work: () async throws(Failure) -> Result) async throws(Failure) -> Result {
        await enter()

        defer {
            leave()
        }

        return try await work()
    }

    private func enter() async {
        guard inside >= limit else {
            inside += 1

            return
        }

        // Whoever leaves hands its place on, so the count stays as it is.
        await withCheckedContinuation { waiting.append($0) }
    }

    private func leave() {
        guard !waiting.isEmpty else {
            inside -= 1

            return
        }

        waiting.removeFirst().resume()
    }
}
