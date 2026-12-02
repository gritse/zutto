//
//  TerminalRelayTests.swift
//  HangarTests
//

import Foundation
import SwiftTerm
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

        let (outputs, answers) = await relay.take(.shellPrinted(Array("a".utf8) + Self.statusQuestion + Array("b".utf8)))

        #expect(outputs == [.shellPrinted(Array("a\u{1B}\\b".utf8), read: 6)])
        #expect(answers == Self.statusAnswer)
    }

    @Test func outputThatWasOnlyAQuestionLeavesItsPlaceholder() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.shellPrinted(Self.statusQuestion))

        #expect(outputs == [.shellPrinted(Array("\u{1B}\\".utf8), read: 4)])
        #expect(answers == Self.statusAnswer)
    }

    @Test func textOfTheAppGoesOnAsItIs() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.appPrinted(Self.statusQuestion))

        #expect(outputs == [.appPrinted(Self.statusQuestion)])
        #expect(answers.isEmpty)
    }

    @Test func sizeOfTheWindowIsAnsweredAfterItChanged() async {
        let relay = TerminalRelay()

        let resized = await relay.take(.windowResized(TerminalSize(cols: 120, rows: 40, cellWidth: 0, cellHeight: 0)))
        let asked = await relay.take(.shellPrinted(Array("\u{1B}[18t".utf8)))

        #expect(resized.outputs.isEmpty)
        #expect(resized.answers.isEmpty)
        #expect(asked.answers == Array("\u{1B}[8;40;120t".utf8))
    }

    @Test func statusThatIsDroppedIsHandedOnForTheWindowToDropIt() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.programStatusCleared)

        #expect(outputs == [.programStatusCleared])
        #expect(answers.isEmpty)
    }

    @Test func shellThatCouldNotBeStartedGoesOnToTheWindowWithTheReason() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.shellFailedToStart("forkFailed(35)"))

        #expect(outputs == [.shellFailedToStart("forkFailed(35)")])
        #expect(answers.isEmpty)
    }

    @Test func endOfTheShellGoesOnToTheWindow() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.shellExited(code: 3))

        #expect(outputs == [.shellExited(code: 3)])
        #expect(answers.isEmpty)
    }

    // MARK: What the headless terminal learned

    /// The window is told after it got the output the title was in. Of two titles in
    /// one read it is told the last.
    @Test func titleIsToldAfterTheOutputItWasSetIn() async {
        let relay = TerminalRelay()
        let printed = Array("\u{1B}]2;one\u{07}a\u{1B}]2;two\u{07}".utf8)

        let (outputs, _) = await relay.take(.shellPrinted(printed))

        #expect(outputs == [.shellPrinted(printed, read: printed.count), .titleChanged("two")])
    }

    @Test func titleIsToldOnceAndAgainWhenItIsSetAgain() async {
        let relay = TerminalRelay()
        let title = Array("\u{1B}]2;same\u{07}".utf8)

        let first = await relay.take(.appPrinted(title))
        let between = await relay.take(.appPrinted(Array("text".utf8)))
        let second = await relay.take(.appPrinted(title))

        #expect(first.outputs == [.appPrinted(title), .titleChanged("same")])
        #expect(between.outputs == [.appPrinted(Array("text".utf8))])
        #expect(second.outputs == [.appPrinted(title), .titleChanged("same")])
    }

    @Test func statusAProgramReportsIsToldAndAgainWhenItIsDropped() async throws {
        let relay = TerminalRelay()
        let report = Array("\u{1B}]7501;state=working:app=test\u{07}".utf8)

        let reported = await relay.take(.shellPrinted(report))
        let dropped = await relay.take(.programStatusCleared)

        guard case .programStatusChanged(let records) = try #require(reported.outputs.last) else {
            Issue.record("The status was to be told, but \(reported.outputs) came out")
            return
        }

        #expect(reported.outputs.count == 2)
        #expect(records.map(\.state) == [.working])
        #expect(records.map(\.app) == ["test"])
        #expect(dropped.outputs == [.programStatusCleared, .programStatusChanged([])])
    }

    /// A status that only a running program keeps up goes with the shell.
    @Test func statusOfAProgramAtWorkIsDroppedWhenTheShellEnds() async {
        let relay = TerminalRelay()

        _ = await relay.take(.shellPrinted(Array("\u{1B}]7501;state=working:app=test\u{07}".utf8)))

        let (outputs, _) = await relay.take(.shellExited(code: 0))

        #expect(outputs == [.shellExited(code: 0), .programStatusChanged([])])
    }

    @Test func fullScreenProgramIsToldWhenItTakesTheTerminalAndWhenItGivesItBack() async {
        let relay = TerminalRelay()
        let enter = Array("\u{1B}[?1049h".utf8)
        let leave = Array("\u{1B}[?1049l".utf8)

        let entered = await relay.take(.shellPrinted(enter))
        let drawn = await relay.take(.shellPrinted(Array("text".utf8)))
        let left = await relay.take(.shellPrinted(leave))

        #expect(entered.outputs == [.shellPrinted(enter, read: 8), .alternateScreenChanged(true)])
        #expect(drawn.outputs == [.shellPrinted(Array("text".utf8), read: 4)])
        #expect(left.outputs == [.shellPrinted(leave, read: 8), .alternateScreenChanged(false)])
    }

    /// A program that takes the terminal and gives it back in one read never had it,
    /// as far as the window is told.
    @Test func fullScreenProgramThatComesAndGoesInOneReadIsNotTold() async {
        let relay = TerminalRelay()
        let printed = Array("\u{1B}[?1049hx\u{1B}[?1049l".utf8)

        let (outputs, _) = await relay.take(.shellPrinted(printed))

        #expect(outputs == [.shellPrinted(printed, read: printed.count)])
    }

    // MARK: A window's terminal comes and goes

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// The paint comes out between what was printed before the window's terminal was
    /// attached and what was printed after, so that terminal gets nothing twice and
    /// misses nothing.
    @Test func paintComesOutBetweenWhatWasPrintedBeforeAndAfter() async throws {
        let relay = TerminalRelay()

        let before = await relay.take(.shellPrinted(bytes("A")))
        let attached = await relay.take(.windowAttached)
        let after = await relay.take(.shellPrinted(bytes("B")))

        guard case .painted(let paint) = try #require(attached.outputs.first) else {
            Issue.record("A paint was to come out, but \(attached.outputs) did")
            return
        }

        #expect(before.outputs == [.shellPrinted(bytes("A"), read: 1)])
        #expect(attached.outputs.count == 1)
        #expect(attached.answers.isEmpty)
        #expect(after.outputs == [.shellPrinted(bytes("B"), read: 1)])

        // A terminal that reads the paint and what came after is where one is that
        // read both.
        let fresh = HeadlessTerminal.painted(with: paint)
        let whole = HeadlessTerminal(cols: paint.size.cols, rows: paint.size.rows)

        fresh.feed("B")
        whole.feed("AB")

        #expect(fresh.fingerprint == whole.fingerprint)
        #expect(fresh.screen.contains("AB"))
    }

    /// The paint is built at the size the headless terminal has, which the window
    /// told it last.
    @Test func paintHasTheSizeTheWindowToldLast() async throws {
        let relay = TerminalRelay()

        _ = await relay.take(.windowResized(TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36)))

        guard case .painted(let paint) = try #require(await relay.take(.windowAttached).outputs.first) else {
            Issue.record("A paint was to come out")
            return
        }

        #expect(paint.size == (120, 40))
    }

    @Test func tabWithoutAWindowsTerminalHasNothingToShowAndStillSaysThatTheShellPrinted() async {
        let relay = TerminalRelay()

        let detached = await relay.take(.windowDetached)
        let printed = await relay.take(.shellPrinted(bytes("hidden\u{1B}]2;title\u{07}")))

        #expect(detached.outputs == [.detached])
        #expect(detached.answers.isEmpty)
        #expect(printed.outputs == [.shellPrinted([], read: 16), .titleChanged("title")])
    }

    /// What was printed while no terminal was attached is in the paint of the next.
    @Test func whatWasPrintedWithoutAWindowsTerminalIsInTheNextPaint() async throws {
        let relay = TerminalRelay()

        _ = await relay.take(.windowDetached)
        _ = await relay.take(.shellPrinted(bytes("hidden")))

        guard case .painted(let paint) = try #require(await relay.take(.windowAttached).outputs.first) else {
            Issue.record("A paint was to come out")
            return
        }

        #expect(HeadlessTerminal.painted(with: paint).screen.contains("hidden"))
    }

    /// Without a window's terminal nobody else answers, so the headless terminal's
    /// answer goes to the shell also where it is the window's to give. With one
    /// again, it is the window's again.
    @Test func questionTheWindowAnswersIsAnsweredHereWhileThereIsNoWindowsTerminal() async {
        let relay = TerminalRelay()
        let question = bytes("\u{1B}Z")

        let attached = await relay.take(.shellPrinted(question))

        _ = await relay.take(.windowDetached)

        let detached = await relay.take(.shellPrinted(question))

        _ = await relay.take(.windowAttached)

        let again = await relay.take(.shellPrinted(question))

        #expect(attached.outputs == [.shellPrinted(question, read: 2)])
        #expect(attached.answers.isEmpty)
        #expect(detached.outputs == [.shellPrinted([], read: 2)])
        #expect(String(decoding: detached.answers, as: UTF8.self).hasPrefix("\u{1B}[?65;"))
        #expect(again.outputs == [.shellPrinted(question, read: 2)])
        #expect(again.answers.isEmpty)
    }

    /// The app's own text still goes out as it is, for a window that drops it: the
    /// headless terminal has it, and so will the next paint.
    @Test func textOfTheAppIsKeptForTheNextPaintWhileThereIsNoWindowsTerminal() async throws {
        let relay = TerminalRelay()

        _ = await relay.take(.windowDetached)

        let shown = await relay.take(.appPrinted(bytes("message\u{1B}[5n")))

        guard case .painted(let paint) = try #require(await relay.take(.windowAttached).outputs.first) else {
            Issue.record("A paint was to come out")
            return
        }

        #expect(shown.outputs == [.appPrinted(bytes("message\u{1B}[5n"))])
        #expect(shown.answers.isEmpty)
        #expect(HeadlessTerminal.painted(with: paint).screen.contains("message"))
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
