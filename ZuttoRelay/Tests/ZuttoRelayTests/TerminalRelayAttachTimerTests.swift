//
//  TerminalRelayAttachTimerTests.swift
//  ZuttoTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The task that ends a wait for a paint, through the relay's `run`, with a wait of the
/// test's own that ends only when it is cancelled.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
@MainActor
struct TerminalRelayAttachTimerTests {
    private static let longCommandStart = "\u{1B}]52;c;" + String(repeating: "QUJD", count: 200)

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    private func paints(in outputs: [RelayOutput]) -> Int {
        outputs.filter { if case .painted = $0 { true } else { false } }.count
    }

    /// A sequence that ends before the wait does cancels the task that would end it,
    /// and the end of a wait of an earlier round that comes in a later wait ends
    /// nothing.
    @Test func waitThatEndsWithItsSequenceCancelsItsTaskAndAnEarlierRoundEndsNothing() async {
        let cancelled = Mutex(0)
        let relay = TerminalRelay(attachWait: .seconds(3600)) { duration in
            do {
                try await Task.sleep(for: duration)
            } catch {
                cancelled.withLock { $0 += 1 }

                throw error
            }
        }
        let inbox = RelayInbox()
        let emitted = Mutex<[RelayOutput]>([])

        let relaying = Task {
            await relay.run(inbox) { _ in } emit: { output in
                emitted.withLock { $0.append(output) }
            }
        }

        inbox.put(.windowDetached)
        inbox.shellPrinted(bytes(Self.longCommandStart))
        inbox.put(.windowAttached)
        inbox.shellPrinted(bytes("\u{1B}\\"))

        await waitUntil { cancelled.withLock { $0 } == 1 }

        #expect(paints(in: emitted.withLock { $0 }) == 1)
        #expect(cancelled.withLock { $0 } == 1)

        // A second wait, which is the second round: the end of the first is stale.
        inbox.put(.windowDetached)
        inbox.shellPrinted(bytes(Self.longCommandStart))
        inbox.put(.windowAttached)
        inbox.put(.windowAttachIsDue(round: 1))
        inbox.shellPrinted(bytes("marker"))

        await waitUntil { emitted.withLock { $0.last } == .shellPrinted([], read: 6) }

        #expect(paints(in: emitted.withLock { $0 }) == 1)

        inbox.shellPrinted(bytes("\u{1B}\\"))

        await waitUntil { cancelled.withLock { $0 } == 2 }

        inbox.close()
        await relaying.value

        #expect(paints(in: emitted.withLock { $0 }) == 2)
        #expect(cancelled.withLock { $0 } == 2)
    }
}
