//
//  PhoneConnection+HeldBack.swift
//  ZuttoEngine
//

internal import ZuttoClient

// A machine that is held back. The state decides until when, and why: the connection
// is told the moment and nothing else. Until then it makes no try for whoever asks
// through `whenOpen`, whom the state does not see; and when the moment comes with the
// app in front it says so, as no return and no change of the network would have the
// state look again.

extension PhoneConnection {
    /// The machine is held back until this moment, or no more. When the moment comes
    /// with the app in front, the connection says so, once: nothing else would have
    /// the machine asked again then.
    func holdBack(until moment: ContinuousClock.Instant?) {
        heldBackUntil = moment
        awaitThePause()
    }

    /// Whether the machine is held back now.
    var isHeldBack: Bool {
        heldBackUntil.map { services.timing.now < $0 } ?? false
    }

    /// Waits for the moment the machine is held back until, while the app is in
    /// front and that moment is still to come, and says when it is over.
    func awaitThePause() {
        pause?.cancel()
        pause = nil

        guard isThere, !isOver, let moment = heldBackUntil, services.timing.now < moment else {
            return
        }

        pause = Task { [timing = services.timing] in
            let left = moment - timing.now

            do {
                if left > .zero {
                    try await timing.sleep(for: left)
                }
            } catch {
                return
            }

            guard self.heldBackUntil == moment, self.isThere, !self.isOver, !Task.isCancelled else {
                return
            }

            self.pause = nil
            self.saidOver = moment
            self.report(.pauseOver)
        }
    }
}
