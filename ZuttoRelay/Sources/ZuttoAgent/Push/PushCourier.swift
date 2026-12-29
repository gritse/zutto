//
//  PushCourier.swift
//  Zutto Agent
//

import ZuttoRelay

/// Sees one message through: hands it to the server, tries again for as long as it is worth
/// it (`PushRetries`), and says how it ended. One that is not wanted any more is given up by
/// cancelling the task that waits for it.
nonisolated struct PushCourier<Time: Clock>: Sendable where Time.Duration == Duration {
    let sending: any PushSending
    let clock: Time
    let log: SessionLog

    /// - Returns: How it ended, or `nil` when it was cancelled before it did: a message that
    ///   the server took in that moment is said as sent.
    func deliver(_ message: PushMessage) async -> PushOutcome? {
        let began = clock.now
        var tries = 0

        while true {
            let answer = await sending.send(message)

            tries += 1

            let said: Int?

            switch answer {
            case .taken:
                return .sent

            case .unknownAddress:
                return .unknownAddress

            case .removed:
                return .removed

            case .refused(let code):
                log.error("The push server refused \(message): \(code)")

                return .refused

            case .noCertificates:
                log.error("No message can be sent to a phone: this machine has no certificates (ca-certificates)")

                return .noCertificates

            case .later(let after, let why):
                guard !Task.isCancelled else {
                    return nil
                }

                log.notice("A message to a phone was not taken, try \(tries): \(why)")
                said = after
            }

            guard let wait = PushRetries.wait(after: tries, said: said, passed: began.duration(to: clock.now)) else {
                return .unreachable
            }

            do {
                try await clock.sleep(for: wait)
            } catch {
                return nil
            }
        }
    }
}

nonisolated extension PushCourier where Time == ContinuousClock {
    init(sending: any PushSending, log: SessionLog) {
        self.init(sending: sending, clock: ContinuousClock(), log: log)
    }
}
