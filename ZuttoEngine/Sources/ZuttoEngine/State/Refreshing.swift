//
//  Refreshing.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Whoever waits in `ZuttoStore.refresh()` for the machines to have answered: each
/// is let go when the store says that none is being connected to any more, when its
/// limit is over, and when its task is cancelled, whichever comes first.
final class Refreshing {
    private var waiting: [Int: CheckedContinuation<Void, Never>] = [:]
    private var waited = 0

    var isAnyoneWaiting: Bool {
        !waiting.isEmpty
    }

    /// Returns once `letGo()` was called, the limit is over or the task is
    /// cancelled.
    func wait(atMost limit: Duration, by timing: any RetryTiming) async {
        waited += 1

        let number = waited

        let limiting = Task {
            try? await timing.sleep(for: limit)

            self.letGo(number)
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume()
                } else {
                    waiting[number] = continuation
                }
            }
        } onCancel: {
            Task { @MainActor in
                self.letGo(number)
            }
        }

        limiting.cancel()
    }

    /// Lets everyone go who waits.
    func letGo() {
        for number in waiting.keys.sorted() {
            letGo(number)
        }
    }

    private func letGo(_ number: Int) {
        waiting.removeValue(forKey: number)?.resume()
    }
}
