//
//  PushTurns.swift
//  Zutto Agent
//

/// Lets so many go at one time, and the others in the order they came.
actor PushTurns {
    private var left: Int
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ most: Int) {
        left = most
    }

    /// Waits for a turn. Whoever has one gives it back, also when it was cancelled
    /// meanwhile, which a wait here does not notice.
    func take() async {
        guard left == 0 else {
            left -= 1

            return
        }

        await withCheckedContinuation { waiting.append($0) }
    }

    /// Hands the turn on.
    func giveBack() {
        guard !waiting.isEmpty else {
            left += 1

            return
        }

        waiting.removeFirst().resume()
    }
}
