//
//  TerminalRelayTests.swift
//  HangarTests
//

import Foundation
import Synchronization
import Testing
@testable import Hangar

/// Escape sequences are written with `\u{1B}` for `ESC`.
@MainActor
struct TerminalRelayTests {
    private static let statusQuestion = Array("\u{1B}[5n".utf8)
    private static let statusAnswer = Array("\u{1B}[0n".utf8)

    // MARK: One input

    @Test func outputOfTheShellGoesOnWithoutTheQuestionThatWasAnswered() async {
        let relay = TerminalRelay()

        let (output, answers) = await relay.take(.shellPrinted(Array("a".utf8) + Self.statusQuestion + Array("b".utf8)))

        #expect(output == .shellPrinted(Array("a\u{1B}\\b".utf8), read: 6))
        #expect(answers == Self.statusAnswer)
    }

    @Test func outputThatWasOnlyAQuestionLeavesItsPlaceholder() async {
        let relay = TerminalRelay()

        let (output, answers) = await relay.take(.shellPrinted(Self.statusQuestion))

        #expect(output == .shellPrinted(Array("\u{1B}\\".utf8), read: 4))
        #expect(answers == Self.statusAnswer)
    }

    @Test func textOfTheAppGoesOnAsItIs() async {
        let relay = TerminalRelay()

        let (output, answers) = await relay.take(.appPrinted(Self.statusQuestion))

        #expect(output == .appPrinted(Self.statusQuestion))
        #expect(answers.isEmpty)
    }

    @Test func sizeOfTheWindowIsAnsweredAfterItChanged() async {
        let relay = TerminalRelay()

        let resized = await relay.take(.windowResized(TerminalSize(cols: 120, rows: 40, cellWidth: 0, cellHeight: 0)))
        let asked = await relay.take(.shellPrinted(Array("\u{1B}[18t".utf8)))

        #expect(resized.output == nil)
        #expect(resized.answers.isEmpty)
        #expect(asked.answers == Array("\u{1B}[8;40;120t".utf8))
    }

    @Test func statusThatIsDroppedIsHandedOnForTheWindowToDropIt() async {
        let relay = TerminalRelay()

        let (output, answers) = await relay.take(.programStatusCleared)

        #expect(output == .programStatusCleared)
        #expect(answers.isEmpty)
    }

    @Test func shellThatCouldNotBeStartedGoesOnToTheWindowWithTheReason() async {
        let relay = TerminalRelay()

        let (output, answers) = await relay.take(.shellFailedToStart("forkFailed(35)"))

        #expect(output == .shellFailedToStart("forkFailed(35)"))
        #expect(answers.isEmpty)
    }

    @Test func endOfTheShellGoesOnToTheWindow() async {
        let relay = TerminalRelay()

        let (output, answers) = await relay.take(.shellExited(code: 3))

        #expect(output == .shellExited(code: 3))
        #expect(answers.isEmpty)
    }

    // MARK: End to end

    /// A thread prints 500 lines, each with a question that is cut in two by the end of
    /// a read, into an inbox that makes it wait until the window gave back what it was
    /// shown. The window gets every line in order, with `ST` where a question was, the
    /// shell gets one answer each, and the end of the shell comes last.
    @Test func everythingComesOutInOrder() async {
        let lines = 500
        let relay = TerminalRelay()
        let inbox = RelayInbox(limit: 64)
        let emitted = Mutex<[RelayOutput]>([])
        let answered = Mutex<[UInt8]>([])

        let relaying = Task {
            await relay.run(inbox) { answers in
                answered.withLock { $0 += answers }
            } emit: { output in
                emitted.withLock { $0.append(output) }

                // The window shows at once what it gets.
                if case .shellPrinted(_, let read) = output {
                    inbox.giveBack(read)
                }
            }
        }

        Thread.detachNewThread {
            for line in 1...lines {
                inbox.shellPrinted(Array("line \(line)\r\n\u{1B}[5".utf8))
                inbox.shellPrinted(Array("n".utf8))
            }

            inbox.put(.shellExited(code: 0))
        }

        await waitUntil(timeout: .seconds(30)) {
            emitted.withLock { $0.last } == .shellExited(code: 0)
        }

        inbox.close()
        await relaying.value

        var window: [UInt8] = []
        var read = 0

        for output in emitted.withLock({ $0 }).dropLast() {
            guard case .shellPrinted(let bytes, let count) = output else {
                Issue.record("Only the shell printed, but \(output) came out")
                continue
            }

            window += bytes
            read += count
        }

        let printed = (1...lines).map { "line \($0)\r\n\u{1B}[5n" }.joined()
        let expected = (1...lines).map { "line \($0)\r\n\u{1B}\\" }.joined()

        #expect(String(decoding: window, as: UTF8.self) == expected)
        #expect(read == printed.utf8.count)
        #expect(emitted.withLock { $0.last } == .shellExited(code: 0))
        #expect(answered.withLock { $0 } == Array(repeating: Self.statusAnswer, count: lines).flatMap(\.self))
    }

    @Test func relayStopsWhenItsInboxIsClosed() async {
        let relay = TerminalRelay()
        let inbox = RelayInbox()

        let relaying = Task {
            await relay.run(inbox) { _ in } emit: { _ in }
        }

        inbox.close()

        // Had the relay gone on, the test would not get past this.
        await relaying.value
    }
}
