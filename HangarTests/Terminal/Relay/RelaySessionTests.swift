//
//  RelaySessionTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The session side with its real inbox, relay and headless terminal, and a shell that
/// is never started.
@MainActor
struct RelaySessionTests {
    /// What comes out of the session until it is closed.
    private func outputs(of session: RelaySession) async -> [RelayOutput] {
        var outputs: [RelayOutput] = []

        for await output in session.outputs {
            outputs.append(output)
        }

        return outputs
    }

    @Test func shellThatWasNeverStartedDoesNotRun() {
        let session = RelaySession()

        #expect(!session.isRunning)
        #expect(session.processes == nil)
    }

    @Test func whatTheAppShowsAndDropsComesOutInTheOrderItWasTold() async {
        let session = RelaySession()

        session.resize(to: TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36))
        session.show([104, 105])
        session.clearProgramStatus()
        session.show([33])

        // The relay takes what was told before the session is closed.
        var seen: [RelayOutput] = []

        for await output in session.outputs {
            seen.append(output)

            if seen.count == 3 {
                break
            }
        }

        #expect(seen == [.appPrinted([104, 105]), .programStatusCleared, .appPrinted([33])])
    }

    @Test func closingEndsTheOutputs() async {
        let session = RelaySession()

        session.close()

        #expect(await outputs(of: session).isEmpty)
    }

    /// Nothing waits for a shell that does not run, and nothing fails.
    @Test func sessionWithoutAShellTakesWhatItIsTold() {
        let session = RelaySession()

        session.write([108, 115][...])
        session.giveBack(2)
        session.terminate()
        session.close()

        #expect(!session.isRunning)
    }
}
