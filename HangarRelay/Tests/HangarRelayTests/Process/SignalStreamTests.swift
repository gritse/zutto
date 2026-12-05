//
//  SignalStreamTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Signals as a stream, with a signal the test process sends itself: `SIGUSR2`, which
/// nothing else here uses, and which is ignored first, as a session process ignores
/// the signals it watches.
@MainActor
struct SignalStreamTests {
    @Test func signalThatArrivesComesOutOfTheStream() async {
        signal(SIGUSR2, SIG_IGN)

        let signals = await SignalStream.of([SIGUSR2])

        let reading = Task { () -> Int32? in
            for await number in signals {
                return number
            }

            return nil
        }

        // Sent once, at once: the stream is handed out when the system watches, so
        // the signal is not one that arrives too early, is ignored, and is gone.
        // After ten seconds the test gives up, and does not hang.
        kill(getpid(), SIGUSR2)

        let givingUp = Task {
            do {
                try await Task.sleep(for: .seconds(10))
            } catch {
                return
            }

            reading.cancel()
        }

        #expect(await reading.value == SIGUSR2)

        givingUp.cancel()
    }

    @Test func streamOfNoSignalsBringsNothing() async {
        let signals = await SignalStream.of([])

        let reading = Task { () -> Int32? in
            for await number in signals {
                return number
            }

            return nil
        }

        try? await Task.sleep(for: .milliseconds(50))
        reading.cancel()

        #expect(await reading.value == nil)
    }
}
