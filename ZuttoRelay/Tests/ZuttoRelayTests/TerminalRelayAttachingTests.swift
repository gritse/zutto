//
//  TerminalRelayAttachingTests.swift
//  ZuttoTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A window's terminal that attaches while the headless terminal is in the middle of a
/// sequence waits for its paint until that sequence ends, a while at most.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@MainActor
struct TerminalRelayAttachingTests {
    /// The start of a clipboard command too long to be kept back whole: the headless
    /// terminal is inside it once it read this.
    private static let longCommandStart = "\u{1B}]52;c;" + String(repeating: "QUJD", count: 200)

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// A relay whose window's terminal was detached, and that read `printed` since.
    private func detachedRelay(
        printed: String,
        attachWait: Duration = TerminalRelay.usualAttachWait,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async -> TerminalRelay {
        let relay = TerminalRelay(attachWait: attachWait, sleep: sleep)

        _ = await relay.take(.windowDetached)
        _ = await relay.take(.shellPrinted(bytes(printed)))

        return relay
    }

    private func paint(in outputs: [RelayOutput]) -> RelayPaint? {
        outputs.lazy.compactMap { output -> RelayPaint? in
            if case .painted(let paint) = output { paint } else { nil }
        }.first
    }

    // MARK: Waiting for the end

    @Test func paintWaitsForTheEndOfASequenceTheShellIsInTheMiddleOf() async throws {
        let relay = await detachedRelay(printed: "before " + Self.longCommandStart)

        let attached = await relay.take(.windowAttached)
        let ended = await relay.take(.shellPrinted(bytes("REVG\u{1B}\\after")))

        #expect(attached.outputs.isEmpty)
        #expect(ended.outputs.dropFirst().first == .shellPrinted(bytes("after"), read: 11))

        let paint = try #require(paint(in: Array(ended.outputs.prefix(1))))
        let fresh = ViewlessTerminal.painted(with: paint)

        fresh.feed("after")

        #expect(fresh.screen.contains("before after"))
        #expect(!fresh.screen.contains("REVG"))
    }

    /// What the shell printed while the window waited is in the paint, and what it
    /// printed after the place where the wait ended comes after the paint: the
    /// window's terminal gets each once.
    @Test func outputDuringTheWaitReachesTheWindowOnce() async throws {
        // 0x9C ends the command, as no character waits for more of its bytes, but the
        // splitter is not sure of that until the next sequence: the text between is
        // read while the window waits.
        let ended = bytes("\u{1B}]2;x") + [0x9C]
        let relay = TerminalRelay()

        _ = await relay.take(.windowDetached)
        _ = await relay.take(.shellPrinted(ended))

        let attached = await relay.take(.windowAttached)
        let during = await relay.take(.shellPrinted(bytes("during ")))
        let marked = await relay.take(.shellPrinted(bytes("\u{1B}[1mafter")))
        let later = await relay.take(.shellPrinted(bytes(" later")))

        #expect(attached.outputs.isEmpty)
        #expect(during.outputs == [.shellPrinted([], read: 7)])
        #expect(marked.outputs.dropFirst().first == .shellPrinted(bytes("after"), read: 9))
        #expect(later.outputs == [.shellPrinted(bytes(" later"), read: 6)])

        let paint = try #require(paint(in: Array(marked.outputs.prefix(1))))
        let fresh = ViewlessTerminal.painted(with: paint)
        let whole = ViewlessTerminal(cols: paint.size.cols, rows: paint.size.rows)

        fresh.feed("after later")
        whole.feed(ended + bytes("during \u{1B}[1mafter later"))

        #expect(fresh.fingerprint == whole.fingerprint)
        #expect(fresh.screen.components(separatedBy: "during").count == 2)
    }

    @Test func paintComesAtOnceBetweenSequences() async {
        let relay = await detachedRelay(printed: "text\u{1B}]52;c;QUJD\u{07}")

        let attached = await relay.take(.windowAttached)

        #expect(paint(in: attached.outputs) != nil)
    }

    /// A short command is kept back whole by the splitter, so neither terminal is
    /// inside it yet: the paint comes at once, and the window gets all of it after.
    @Test func paintDoesNotWaitForACommandThatIsKeptBack() async {
        let relay = await detachedRelay(printed: "text\u{1B}]52;c;QUJD")

        let attached = await relay.take(.windowAttached)
        let ended = await relay.take(.shellPrinted(bytes("REVG\u{07}")))

        #expect(paint(in: attached.outputs) != nil)
        #expect(ended.outputs == [.shellPrinted(bytes("\u{1B}]52;c;QUJDREVG\u{07}"), read: 5)])
    }

    /// The paint at the place where a sequence ended leaves what the splitter learned
    /// after it in the same read: an image that started there is still arriving.
    @Test func sequenceThatStartsAfterTheMarkedPlaceIsStillFollowed() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)
        let image = "\u{1B}_Gf=24,m=1;" + String(repeating: "A", count: 600)

        _ = await relay.take(.windowAttached)

        let ended = await relay.take(.shellPrinted(bytes("\u{1B}\\" + image)))

        _ = await relay.take(.windowDetached)

        let again = await relay.take(.windowAttached)

        #expect(paint(in: ended.outputs) != nil)
        #expect(ended.outputs.last == .shellPrinted(bytes(image), read: image.utf8.count + 2))
        #expect(again.outputs.isEmpty)
    }

    // MARK: Half a character

    /// The first bytes of `日`, printed before the window's terminal attached, and its
    /// last byte after: the window gets the whole character.
    @Test func characterWhoseBytesTheAttachSplitsReachesTheWindowWhole() async throws {
        let relay = TerminalRelay()

        _ = await relay.take(.windowDetached)
        _ = await relay.take(.shellPrinted(bytes("start\r\n") + [0xE6, 0x97]))

        let attached = await relay.take(.windowAttached)
        let rest = await relay.take(.shellPrinted([0xA5] + bytes("\r\n")))
        let paint = try #require(paint(in: attached.outputs))
        let fresh = ViewlessTerminal.painted(with: paint)

        #expect(rest.outputs == [.shellPrinted([0xE6, 0x97, 0xA5] + bytes("\r\n"), read: 3)])

        fresh.feed([0xE6, 0x97, 0xA5] + bytes("\r\n"))

        #expect(fresh.screen.contains("日"))
        #expect(!fresh.screen.contains("¥"))
    }

    // MARK: The end of the wait

    /// A program that never ends its string holds the window back no longer than the
    /// wait, which the relay ends by itself.
    @Test func waitEndsByItselfAfterItsTime() async {
        let waited = Mutex<[Duration]>([])
        let relay = TerminalRelay(attachWait: .milliseconds(300)) { duration in
            waited.withLock { $0.append(duration) }
        }
        let inbox = RelayInbox()
        let emitted = Mutex<[RelayOutput]>([])

        let relaying = Task {
            await relay.run(inbox) { _ in } emit: { output in
                emitted.withLock { $0.append(output) }
            }
        }

        inbox.put(.windowDetached)
        inbox.shellPrinted(bytes("before " + Self.longCommandStart))
        inbox.put(.windowAttached)

        await waitUntil { emitted.withLock { $0.contains { if case .painted = $0 { true } else { false } } } }

        inbox.close()
        await relaying.value

        let outputs = emitted.withLock { $0 }

        #expect(paint(in: outputs).map { ViewlessTerminal.painted(with: $0).screen.contains("before") } == true)
        #expect(waited.withLock { $0 } == [.milliseconds(300)])
    }

    /// A wait that ended with the sequence leaves the end of a wait before it with
    /// nothing to do: it paints nothing a second time.
    @Test func endOfAnEarlierWaitPaintsNothing() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let ended = await relay.take(.shellPrinted(bytes("\u{1B}\\")))
        let due = await relay.take(.windowAttachIsDue(round: 0))

        #expect(paint(in: ended.outputs) != nil)
        #expect(due.outputs.isEmpty)
    }

    @Test func waitOfAnotherRoundIsNotEnded() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let due = await relay.take(.windowAttachIsDue(round: 7))

        #expect(due.outputs.isEmpty)
    }

    @Test func paintComesBeforeTheEndOfTheShell() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let exited = await relay.take(.shellExited(code: 0))

        #expect(exited.outputs.count == 2)
        #expect(paint(in: Array(exited.outputs.prefix(1))) != nil)
        #expect(exited.outputs.last == .shellExited(code: 0))
    }

    /// The window counts on a paint for each attach it asked for: one that goes while
    /// it waits gets the paint first, and then hears that it is gone.
    @Test func windowThatGoesWhileItWaitsIsPaintedFirst() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let detached = await relay.take(.windowDetached)
        let ended = await relay.take(.shellPrinted(bytes("REVG\u{1B}\\after")))

        #expect(detached.outputs.count == 2)
        #expect(paint(in: Array(detached.outputs.prefix(1))) != nil)
        #expect(detached.outputs.last == .detached)
        #expect(ended.outputs == [.shellPrinted([], read: 11)])
    }

    /// A program that asked for focus reports hears that the focus is gone, as from
    /// any window that goes.
    @Test func windowThatGoesWhileItWaitsReportsTheFocusGone() async {
        let relay = await detachedRelay(printed: "\u{1B}[?1004h" + Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let detached = await relay.take(.windowDetached)

        #expect(detached.answers == bytes("\u{1B}[O"))
    }

    @Test func secondAttachWhileTheWindowWaitsGetsAPaintOfItsOwn() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        let first = await relay.take(.windowAttached)
        let second = await relay.take(.windowAttached)
        let ended = await relay.take(.shellPrinted(bytes("\u{1B}\\after")))

        #expect(first.outputs.isEmpty)
        #expect(second.outputs.isEmpty)
        #expect(ended.outputs.prefix(2).allSatisfy { if case .painted = $0 { true } else { false } })
        #expect(ended.outputs.dropFirst(2) == [.shellPrinted(bytes("after"), read: 7)])
    }

    @Test func attachDetachAndAttachWhileTheWindowWaitsGetTwoPaints() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        let first = await relay.take(.windowAttached)
        let detached = await relay.take(.windowDetached)
        let second = await relay.take(.windowAttached)
        let paints = (first.outputs + detached.outputs + second.outputs).compactMap { output -> RelayPaint? in
            if case .painted(let paint) = output { paint } else { nil }
        }

        #expect(paints.count == 2)
        #expect(detached.outputs.last == .detached)
        #expect(paint(in: second.outputs) != nil)
    }

    @Test func paintComesBeforeWhatTheAppShows() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let shown = await relay.take(.appPrinted(bytes("message")))

        #expect(shown.outputs.count == 2)
        #expect(paint(in: Array(shown.outputs.prefix(1))) != nil)
        #expect(shown.outputs.last == .appPrinted(bytes("message")))
    }

    // MARK: A wait that runs out

    /// The paint cuts the command short in both terminals. The rest of it is dropped
    /// for both, up to where it ends, so that it does not show as text.
    @Test func restOfACommandAWaitRanOutInIsDropped() async throws {
        let relay = await detachedRelay(printed: "before " + Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let due = await relay.take(.windowAttachIsDue(round: 0))
        let rest = String(repeating: "REVG", count: 100) + "\u{07}after"
        let printed = await relay.take(.shellPrinted(bytes(rest)))
        let paint = try #require(paint(in: due.outputs))
        let fresh = ViewlessTerminal.painted(with: paint)

        #expect(printed.outputs == [.shellPrinted(bytes("after"), read: rest.utf8.count)])

        fresh.feed("after")

        #expect(fresh.screen.contains("before after"))
        #expect(!fresh.screen.contains("REVG"))
    }

    /// An image's rest ends at the `ESC` of its `ST`, which goes on as any sequence.
    @Test func restOfAnImageAWaitRanOutInIsDroppedUpToItsEnd() async {
        let relay = await detachedRelay(printed: "\u{1B}_Gf=24,m=1;" + String(repeating: "A", count: 100))

        _ = await relay.take(.windowAttached)
        _ = await relay.take(.windowAttachIsDue(round: 0))

        let printed = await relay.take(.shellPrinted(bytes("AAAA\u{1B}\\after")))

        #expect(printed.outputs == [.shellPrinted(bytes("\u{1B}\\after"), read: 11)])
    }

    /// What the shell asks while the window waits is answered here, as nobody else
    /// would, and the window gets nothing of it: the question that ends the sequence
    /// is read before the paint.
    @Test func questionWhileTheWindowWaitsIsAnsweredHere() async {
        let relay = await detachedRelay(printed: Self.longCommandStart)

        _ = await relay.take(.windowAttached)

        let asked = await relay.take(.shellPrinted(bytes("\u{1B}[5n")))

        #expect(asked.answers == bytes("\u{1B}[0n"))
        #expect(paint(in: Array(asked.outputs.prefix(1))) != nil)
        #expect(asked.outputs.dropFirst().first == .shellPrinted([], read: 4))
    }
}
