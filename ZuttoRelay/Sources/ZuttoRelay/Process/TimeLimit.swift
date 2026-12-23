//
//  TimeLimit.swift
//  Zutto
//

/// Waiting for something for a while, and no longer. The work is not cancelled when
/// the time is up: what is waited for here cannot be, as a peer that reads what was
/// sent to it, or a line on a pipe. It goes on, and whoever waited goes on without it.
///
/// No group of tasks is used for it, on purpose: a group waits for all of its tasks,
/// and the one whose work never ends would hold it for good.
public nonisolated enum TimeLimit {
    /// What the work comes to, or `nil` when it has not ended within the limit.
    public static func result<Result: Sendable>(
        within limit: Duration,
        of work: @escaping @Sendable () async -> Result
    ) async -> Result? {
        let (results, result) = AsyncStream.makeStream(of: Result?.self)

        Task {
            result.yield(await work())
        }

        let givingUp = Task {
            do {
                try await Task.sleep(for: limit)
            } catch {
                return
            }

            result.yield(nil)
        }

        defer {
            givingUp.cancel()
        }

        for await first in results {
            return first
        }

        return nil
    }

    /// Whether the work ended within the limit.
    package static func finishes(within limit: Duration, _ work: @escaping @Sendable () async -> Void) async -> Bool {
        let finished = await result(within: limit) {
            await work()

            return true
        }

        return finished ?? false
    }
}
