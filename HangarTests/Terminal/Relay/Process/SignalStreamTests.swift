//
//  SignalStreamTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// Signals as a stream, with a signal the test process sends itself: `SIGUSR2`, which
/// nothing else here uses, and which is ignored first, as a session process ignores
/// the signals it watches.
@MainActor
struct SignalStreamTests {
    @Test func signalThatArrivesComesOutOfTheStream() async {
        signal(SIGUSR2, SIG_IGN)

        let signals = SignalStream.of([SIGUSR2])

        let reading = Task { () -> Int32? in
            for await number in signals {
                return number
            }

            return nil
        }

        // The signal is sent until it came out: one that arrives before the system
        // watches for it is ignored, and gone. After ten seconds the test gives up,
        // and does not hang.
        let sending = Task {
            for _ in 0..<500 {
                kill(getpid(), SIGUSR2)

                do {
                    try await Task.sleep(for: .milliseconds(20))
                } catch {
                    return
                }
            }

            reading.cancel()
        }

        #expect(await reading.value == SIGUSR2)

        sending.cancel()
    }

    @Test func streamOfNoSignalsBringsNothing() async {
        let signals = SignalStream.of([])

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
