//
//  CatalogHandler+Keeping.swift
//  Hangar
//

import HangarRelay

// How the handler keeps a connection: connects, follows it to its end, and connects
// again as its machine's `Times` say.

extension CatalogHandler {
    /// Connects, follows the connection to its end, and connects again, until no
    /// agent is reached for `times.tries` tries in a row, the connection ended in a
    /// way that is not tried again by itself, or the handler is stopped.
    func keepConnected() async {
        var failed = 0
        var trouble = CatalogTrouble.connectionEnded

        while failed < times.tries {
            if failed > 0 {
                try? await Task.sleep(for: times.pause)
            }

            guard !Task.isCancelled else {
                return
            }

            do throws(CatalogTrouble) {
                let lines = try await agent.connect()

                sentAt = [:]
                onAction(.connected(machine, seed: seed, build: build))

                let followed = await follow(lines)

                failed = followed.delivered ? 1 : failed + 1

                // A connection given up for a request left unanswered is that, however
                // `ssh` ended after it.
                trouble = sentAt.isEmpty ? followed.ending ?? .connectionEnded : .noReply

                guard times.reconnects == .afterHandOver else {
                    continue
                }

                guard followed.isHandOver, mayReconnectAfterHandOver() else {
                    trouble = followed.isHandOver ? .handingOver : trouble

                    break
                }

                try? await Task.sleep(for: times.handOverPause)

                failed = 0
            } catch {
                failed += 1
                trouble = error
            }
        }

        guard !Task.isCancelled else {
            return
        }

        onAction(.unreachable(machine, trouble))
    }

    /// Whether a connection that ended with a hand-over is made again by itself: not
    /// more than `times.handOversAtMost` times in `times.handOverWindow`. Counts it
    /// when it is.
    private func mayReconnectAfterHandOver() -> Bool {
        let now = ContinuousClock.now

        handOvers.removeAll { $0 + times.handOverWindow < now }

        guard handOvers.count < times.handOversAtMost else {
            return false
        }

        handOvers.append(now)

        return true
    }
}
