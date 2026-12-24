//
//  TerminalRelayTests.swift
//  ZuttoTests
//

import Foundation
import SwiftTerm
import Synchronization
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    /// Without a window's terminal the relay hands the shell what the headless one
    /// tells a program of other colors: nobody else tells it.
    @Test func newColorsWithoutAWindowAreToldToAProgramThatAsked() async {
        let relay = TerminalRelay()
        var light = WindowColors.sample

        light.background = WindowColor(red8: 0xF0, green8: 0xF0, blue8: 0xF0)

        _ = await relay.take(.windowRestyled(.sample))
        _ = await relay.take(.windowDetached)
        _ = await relay.take(.shellPrinted(Array("\u{1B}[?2031h".utf8)))

        let restyled = await relay.take(.windowRestyled(light))

        #expect(restyled.outputs.isEmpty)
        #expect(restyled.answers == Array("\u{1B}[?997;2n".utf8))
    }

    /// There was no status to drop, so the window has nothing to hear.
    @Test func droppingAStatusNobodyReportedTellsNothing() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.programStatusCleared)

        #expect(outputs.isEmpty)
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

    /// Why the scripts of the shell integration keep out of a title every byte that
    /// is part of no character: the reader takes a byte 0x9C on its own for the end
    /// of the title, and what follows it is text on the screen. A letter that has
    /// that byte in it, as the Cyrillic М, is a letter.
    @Test func byte9CThatIsPartOfNoCharacterEndsATitleAndInALetterDoesNot() async {
        let relay = TerminalRelay()
        let lone = Array("\u{1B}]2;one".utf8) + [0x9C] + Array("two\u{07}".utf8)
        let letter = Array("\u{1B}]2;Москва\u{07}".utf8)

        let (first, _) = await relay.take(.shellPrinted(lone))
        let (second, _) = await relay.take(.shellPrinted(letter))

        #expect(first.dropFirst() == [.titleChanged("one")])
        #expect(second.dropFirst() == [.titleChanged("Москва")])
    }

    /// A shell's script says at each prompt that the shell may be in another folder,
    /// in the same write as it takes its title down. That comes out after the output
    /// and before the title: whoever shows the folder where the title was has been
    /// told to look by then. However many came in one read, it is said once.
    @Test func promptSignalIsToldAfterItsOutputAndBeforeTheTitleThatCameWithIt() async {
        let relay = TerminalRelay()
        let signal = PromptSignal.bytes
        let printed = signal + Array("\u{1B}]2;\u{07}> ".utf8)
        let twice = signal + Array("text".utf8) + signal

        let (first, answers) = await relay.take(.shellPrinted(printed))
        let (second, _) = await relay.take(.shellPrinted(twice))
        let (third, _) = await relay.take(.shellPrinted(Array("text".utf8)))

        #expect(first == [.shellPrinted(printed, read: printed.count), .directoryReported, .titleChanged("")])
        #expect(answers.isEmpty)
        #expect(second == [.shellPrinted(twice, read: twice.count), .directoryReported])
        #expect(third == [.shellPrinted(Array("text".utf8), read: 4)])
    }

    /// A folder that the person's own setup or a program reports, OSC 7, says the
    /// same, with a value or without one, and what it names is not told: nothing
    /// here reads it. A tab without a window's terminal is told all the same.
    @Test func reportedFolderSaysThatTheShellMayBeElsewhereAndNotWhere() async {
        let relay = TerminalRelay()
        let full = bytes("\u{1B}]7;file://host/Users/me/work\u{07}")
        let empty = bytes("\u{1B}]7;\u{07}")

        let (first, _) = await relay.take(.shellPrinted(full))
        let (second, _) = await relay.take(.shellPrinted(empty))

        #expect(first == [.shellPrinted(full, read: full.count), .directoryReported])
        #expect(second == [.shellPrinted(empty, read: empty.count), .directoryReported])

        _ = await relay.take(.windowDetached)

        let hidden = await relay.take(.shellPrinted(PromptSignal.bytes))

        #expect(hidden.outputs == [.shellPrinted([], read: PromptSignal.bytes.count), .directoryReported])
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

    @Test func statusAProgramReportsIsToldAndAgainWhenItIsDropped() async {
        let relay = TerminalRelay()
        let report = Array("\u{1B}]7501;state=working:app=test\u{07}".utf8)

        let reported = await relay.take(.shellPrinted(report))
        let dropped = await relay.take(.programStatusCleared)

        let working = RelayProgramStatus(id: "", state: .working, app: "test")

        #expect(reported.outputs == [.shellPrinted(report, read: report.count), .programStatusChanged([working])])
        #expect(dropped.outputs == [.programStatusChanged([])])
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
        let fresh = ViewlessTerminal.painted(with: paint)
        let whole = ViewlessTerminal(cols: paint.size.cols, rows: paint.size.rows)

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

    /// A program that asked for focus reports is told that the focus is gone when the
    /// window's terminal goes. That terminal is closed by then and says nothing.
    @Test func detachingSendsTheShellAFocusReportWhenAProgramAskedForThem() async {
        let relay = TerminalRelay()

        _ = await relay.take(.shellPrinted(bytes("\u{1B}[?1004h")))

        let detached = await relay.take(.windowDetached)
        let attached = await relay.take(.windowAttached)

        #expect(detached.outputs == [.detached])
        #expect(detached.answers == bytes("\u{1B}[O"))
        #expect(attached.answers.isEmpty)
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

        #expect(ViewlessTerminal.painted(with: paint).screen.contains("hidden"))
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
        #expect(ViewlessTerminal.painted(with: paint).screen.contains("message"))
    }

    /// A shell that ends around an attach: both come out in the order they were put
    /// in, and a paint is built also of a terminal whose shell is gone, with what the
    /// shell left on it.
    @Test(arguments: [true, false])
    func endOfTheShellAndThePaintComeOutInTheOrderTheyHappened(attachesFirst: Bool) async {
        let relay = TerminalRelay()
        let inbox = RelayInbox()
        let emitted = Mutex<[RelayOutput]>([])

        let relaying = Task {
            await relay.run(inbox) { _ in } emit: { output in
                emitted.withLock { $0.append(output) }
            }
        }

        inbox.shellPrinted(bytes("left by the shell"))
        inbox.giveBack(17)

        if attachesFirst {
            inbox.put(.windowAttached)
            inbox.put(.shellExited(code: 0))
        } else {
            inbox.put(.shellExited(code: 0))
            inbox.put(.windowAttached)
        }

        await waitUntil { emitted.withLock { $0.count } == 3 }

        inbox.close()
        await relaying.value

        let outputs = emitted.withLock { $0 }
        let paints = outputs.compactMap { output -> RelayPaint? in
            if case .painted(let paint) = output { paint } else { nil }
        }
        let ended = outputs.firstIndex(of: .shellExited(code: 0))
        let painted = outputs.firstIndex { if case .painted = $0 { true } else { false } }

        #expect(outputs.count == 3)
        #expect(paints.count == 1)
        #expect(paints.first.map { ViewlessTerminal.painted(with: $0).screen.contains("left by the shell") } == true)
        #expect((painted ?? 0 < ended ?? 0) == attachesFirst)
    }

    // MARK: What the shell is to the system

    /// A relay that runs on an inbox, with a shell the test plays: what it is to the
    /// system is what `shell` holds, and `asked` counts how often the relay looked.
    private final class PlayedShell: Sendable {
        let inbox = RelayInbox()
        let shell = Mutex<ShellProcesses?>(nil)
        let asked = Mutex(0)
        let emitted = Mutex<[RelayOutput]>([])

        /// What the shell becomes with each look, one after the other, for a test
        /// in which it changes between two looks and not when the test gets to it.
        let becomes = Mutex<[ShellProcesses?]>([])

        nonisolated func run(_ relay: TerminalRelay) -> Task<Void, Never> {
            Task {
                await relay.run(self.inbox) {
                    self.asked.withLock { $0 += 1 }

                    if let next = self.becomes.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) {
                        self.shell.withLock { $0 = next }
                    }

                    return self.shell.withLock { $0 }
                } answer: { _ in
                } emit: { output in
                    self.emitted.withLock { $0.append(output) }
                }
            }
        }

        var outputs: [RelayOutput] {
            emitted.withLock { $0 }
        }
    }

    @Test func processesAreToldOnlyWhenTheyAreOtherOnes() async {
        let relay = TerminalRelay()
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)
        let inProgram = ShellProcesses(shell: 500, foreground: 612)

        #expect(await relay.noteProcesses(nil) == nil)
        #expect(await relay.noteProcesses(atPrompt) == .processesChanged(atPrompt))
        #expect(await relay.noteProcesses(atPrompt) == nil)
        #expect(await relay.noteProcesses(inProgram) == .processesChanged(inProgram))
        #expect(await relay.noteProcesses(nil) == .processesChanged(nil))
        #expect(await relay.noteProcesses(nil) == nil)
    }

    /// A shell that starts without printing has a process all the same. A program it
    /// then runs is told before the output it was noticed with, and so is the end,
    /// before the shell is said to have ended.
    @Test func processesAreToldAfterTheStartWithAReadAndBeforeTheEnd() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay())
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)
        let inProgram = ShellProcesses(shell: 500, foreground: 612)

        played.shell.withLock { $0 = atPrompt }
        played.inbox.put(.shellStarted)
        played.inbox.shellPrinted(bytes("prompt"))

        await waitUntil { played.outputs.count == 2 }

        played.shell.withLock { $0 = inProgram }
        played.inbox.shellPrinted(bytes("printed"))

        await waitUntil { played.outputs.count == 4 }

        played.shell.withLock { $0 = nil }
        played.inbox.put(.shellExited(code: 0))

        await waitUntil { played.outputs.count == 6 }

        played.inbox.close()
        await relaying.value

        #expect(played.outputs == [
            .processesChanged(atPrompt),
            .shellPrinted(bytes("prompt"), read: 6),
            .processesChanged(inProgram),
            .shellPrinted(bytes("printed"), read: 7),
            .processesChanged(nil),
            .shellExited(code: 0),
        ])
    }

    /// The shell is looked at with its own news alone. What the app shows and what
    /// the window does asks nothing, and tells nothing about the shell.
    @Test func shellIsNotLookedAtForWhatTheAppAndTheWindowDo() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay())

        played.shell.withLock { $0 = ShellProcesses(shell: 500, foreground: 500) }

        played.inbox.put(.appPrinted(bytes("message")))
        played.inbox.put(.windowResized(TerminalSize(cols: 120, rows: 40, cellWidth: 0, cellHeight: 0)))
        played.inbox.put(.windowRestyled(.sample))
        played.inbox.put(.programStatusCleared)
        played.inbox.put(.windowDetached)
        played.inbox.put(.windowAttached)

        await waitUntil { played.outputs.count == 3 }

        played.inbox.close()
        await relaying.value

        #expect(played.asked.withLock { $0 } == 0)
        #expect(played.outputs.first == .appPrinted(bytes("message")))
        #expect(played.outputs.dropFirst().first == .detached)
        #expect(!played.outputs.contains { if case .processesChanged = $0 { true } else { false } })
    }

    @Test func shellIsLookedAtWithEachOfItsOwnNewsAndForAWindowThatConnects() {
        let news: [RelayInput] = [
            .shellStarted, .shellPrinted([65]), .lookAtShell, .shellFailedToStart("reason"), .shellExited(code: nil),
            .windowConnected,
        ]

        #expect(news.map(\.isNewsOfTheShell) == [true, true, true, true, true, true])
        #expect(!RelayInput.windowDisconnected.isNewsOfTheShell)
    }

    // MARK: A window connects and goes

    /// A window whose connection ended leaves the tab without a window's terminal, as
    /// one that detached does: nothing goes on to a window, and a program that
    /// listens is told that the focus is gone.
    @Test func windowThatIsGoneLeavesTheTabWithoutAWindowsTerminal() async {
        let relay = TerminalRelay()

        _ = await relay.take(.shellPrinted(bytes("\u{1B}[?1004h")))

        let gone = await relay.take(.windowDisconnected)
        let printed = await relay.take(.shellPrinted(bytes("hidden")))

        #expect(gone.outputs == [.detached])
        #expect(gone.answers == bytes("\u{1B}[O"))
        #expect(printed.outputs == [.shellPrinted([], read: 6)])
    }

    /// A tab that was detached already is not detached a second time when its
    /// window goes: the program was told.
    @Test func windowThatGoesFromADetachedTabTellsTheProgramNothingMore() async {
        let relay = TerminalRelay()

        _ = await relay.take(.shellPrinted(bytes("\u{1B}[?1004h")))
        _ = await relay.take(.windowDetached)

        #expect(await relay.take(.windowDisconnected).answers.isEmpty)
    }

    @Test func windowThatConnectsHasNothingForTheHeadlessTerminal() async {
        let relay = TerminalRelay()

        let (outputs, answers) = await relay.take(.windowConnected)

        #expect(outputs.isEmpty)
        #expect(answers.isEmpty)
    }

    /// A window that connects is told what the shell is to the system, also when
    /// that is what the window before it was told: this one was told nothing.
    @Test func windowThatConnectsIsToldTheProcessesAlsoWhenTheyDidNotChange() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: []))
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)

        played.shell.withLock { $0 = atPrompt }
        played.inbox.put(.shellStarted)
        played.inbox.put(.windowDisconnected)
        played.inbox.put(.windowConnected)
        played.inbox.put(.windowConnected)

        await waitUntil { played.outputs.count == 4 }

        played.inbox.close()
        await relaying.value

        #expect(played.outputs == [
            .processesChanged(atPrompt),
            .detached,
            .windowConnected(atPrompt),
            .windowConnected(atPrompt),
        ])
    }

    /// With no window nobody would hear what the shell is to the system, and a
    /// change that was noted would count as told. So the shell is not asked then, with
    /// a read either, and the window that connects next is told what it is by then.
    @Test func shellIsNotLookedAtWhileNoWindowIsConnected() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: []))

        played.shell.withLock { $0 = Self.atPrompt }
        played.inbox.put(.shellStarted)
        played.inbox.put(.windowDisconnected)

        await waitUntil { played.outputs.count == 2 }

        let askedBefore = played.asked.withLock { $0 }

        played.shell.withLock { $0 = Self.inProgram }
        played.inbox.shellPrinted(bytes("printed"))
        played.inbox.put(.lookAtShell)
        played.inbox.put(.appPrinted(bytes("marker")))

        await waitUntil { played.outputs.count == 4 }

        #expect(played.asked.withLock { $0 } == askedBefore)

        played.inbox.put(.windowConnected)

        await waitUntil { played.outputs.count == 5 }

        played.inbox.close()
        await relaying.value

        #expect(played.outputs == [
            .processesChanged(Self.atPrompt),
            .detached,
            .shellPrinted([], read: 7),
            .appPrinted(bytes("marker")),
            .windowConnected(Self.inProgram),
        ])
    }

    /// The looks the relay takes by itself stop with the window, and are taken up
    /// again when a window connects: a program that started meanwhile, and one that
    /// starts later without printing, are both noticed.
    @Test func looksStopWithTheWindowAndAreTakenUpAgainWhenOneConnects() async throws {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(20)]))

        played.shell.withLock { $0 = Self.atPrompt }
        played.inbox.put(.shellStarted)

        await waitUntil { played.asked.withLock { $0 } >= 3 }

        played.inbox.put(.windowDisconnected)

        await waitUntil { played.outputs.contains(.detached) }

        // A look that was in the inbox already may still be on its way out of it.
        played.inbox.put(.appPrinted(bytes("marker")))

        await waitUntil { played.outputs.contains(.appPrinted(bytes("marker"))) }

        let askedWhenGone = played.asked.withLock { $0 }

        try await Task.sleep(for: .milliseconds(150))

        #expect(played.asked.withLock { $0 } == askedWhenGone)

        played.inbox.put(.windowConnected)

        await waitUntil { played.asked.withLock { $0 } >= askedWhenGone + 3 }

        played.shell.withLock { $0 = Self.inProgram }

        await waitUntil { played.outputs.last == .processesChanged(Self.inProgram) }

        played.inbox.close()
        await relaying.value

        #expect(played.asked.withLock { $0 } >= askedWhenGone + 3)
        #expect(played.outputs.last == .processesChanged(Self.inProgram))
    }

    /// A shell that could not be started has no process, and nothing is told about one.
    @Test func shellThatCouldNotBeStartedTellsNoProcesses() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay())

        played.inbox.put(.shellFailedToStart("forkFailed(35)"))
        played.inbox.put(.shellStarted)
        played.inbox.put(.appPrinted(bytes("last")))

        await waitUntil { played.outputs.count == 2 }

        played.inbox.close()
        await relaying.value

        #expect(played.asked.withLock { $0 } == 2)
        #expect(played.outputs == [.shellFailedToStart("forkFailed(35)"), .appPrinted(bytes("last"))])
    }

    // MARK: Looks without news

    private static let atPrompt = ShellProcesses(shell: 500, foreground: 500)
    private static let inProgram = ShellProcesses(shell: 500, foreground: 612)

    /// A shell echoes the Return before it starts the program, so with its last read
    /// it still had the terminal. A program that prints nothing causes no other read,
    /// and is noticed all the same, a moment after the shell last printed.
    @Test func programThatPrintsNothingIsNoticedAMomentAfterTheShellPrinted() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(50)]))

        // The shell has the terminal when it echoes the command, and the program
        // has it by the time the relay looks again.
        played.becomes.withLock { $0 = [Self.atPrompt, Self.inProgram] }
        played.inbox.shellPrinted(bytes("sleep 20\r\n"))

        await waitUntil { played.outputs.count == 3 }

        played.inbox.close()
        await relaying.value

        #expect(played.outputs == [
            .processesChanged(Self.atPrompt),
            .shellPrinted(bytes("sleep 20\r\n"), read: 10),
            .processesChanged(Self.inProgram),
        ])
    }

    /// The second program of `sleep 1; sleep 100` starts long after the shell
    /// printed, and prints nothing. The relay goes on looking, at gaps that grow, and
    /// then at the last of them for as long as the shell runs: here the program is
    /// there with the sixth look, three looks after the gaps were used up.
    @Test func programThatStartsLongAfterTheShellPrintedIsNoticed() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(10), .milliseconds(20), .milliseconds(40)]))

        played.becomes.withLock { $0 = Array(repeating: Self.atPrompt, count: 6) + [Self.inProgram] }
        played.inbox.shellPrinted(bytes("sleep 1; sleep 100\r\n"))

        await waitUntil { played.outputs.count == 3 }

        played.inbox.close()
        await relaying.value

        #expect(played.outputs.last == .processesChanged(Self.inProgram))
        #expect(played.asked.withLock { $0 } >= 7)
    }

    /// Right after the start the shell's process may not have its pty yet, and then
    /// prints nothing for a while. The start is followed by looks as a read is.
    @Test func shellThatStartedSilentlyIsLookedAtAgain() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(20)]))
        let beforeItHasThePty = ShellProcesses(shell: 500, foreground: 77)

        played.becomes.withLock { $0 = [beforeItHasThePty, Self.atPrompt] }
        played.inbox.put(.shellStarted)

        await waitUntil { played.outputs.count == 2 }

        played.inbox.close()
        await relaying.value

        #expect(played.outputs == [.processesChanged(beforeItHasThePty), .processesChanged(Self.atPrompt)])
    }

    /// A prompt sat idle, so the relay waits for a look that is seconds off. Then a
    /// command is entered: the shell echoes it, still in front, and starts a program
    /// that prints nothing. The echo is news, and the look a moment after it comes
    /// a moment after it, not when the long wait is over.
    @Test func programEnteredAtAPromptThatSatIdleIsNoticedAMomentAfterTheEcho() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(20), .seconds(5)]))

        // At the prompt for the first read and the look after it, and for the echo.
        // The program has the terminal by the look after the echo.
        played.becomes.withLock { $0 = [Self.atPrompt, Self.atPrompt, Self.atPrompt, Self.inProgram] }
        played.inbox.shellPrinted(bytes("prompt"))

        await waitUntil { played.asked.withLock { $0 } == 2 }

        let entered = ContinuousClock.now

        played.inbox.shellPrinted(bytes("sleep 20\r\n"))

        await waitUntil(timeout: .seconds(8)) { played.outputs.last == .processesChanged(Self.inProgram) }

        let took = ContinuousClock.now - entered

        played.inbox.close()
        await relaying.value

        #expect(played.outputs.last == .processesChanged(Self.inProgram))
        #expect(took < .seconds(3), "The program was noticed after \(took), with the long wait and not after the echo")
    }

    /// One look follows a burst, however many reads it had, and it tells nothing when
    /// nothing changed. One task waits for it through all of the burst: no read
    /// starts another. The gap is long here, so that a relay that is slow to get its
    /// turn in a busy test run still takes the five reads as one burst.
    @Test func shellIsLookedAtOnceAfterABurstOfOutput() async throws {
        let played = PlayedShell()
        let relay = TerminalRelay(lookGaps: [.seconds(1)])
        let relaying = played.run(relay)

        played.shell.withLock { $0 = Self.atPrompt }

        for _ in 1...5 {
            played.inbox.shellPrinted(bytes("line\r\n"))
        }

        await waitUntil { played.asked.withLock { $0 } == 6 }
        try await Task.sleep(for: .milliseconds(200))

        let tasks = await relay.lookRound

        played.inbox.close()
        await relaying.value

        #expect(tasks == 1)
        #expect(played.asked.withLock { $0 } == 6)
        #expect(played.outputs.count == 6)
        #expect(played.outputs.first == .processesChanged(Self.atPrompt))
    }

    /// The looks that go on for as long as a shell runs may come a little late, so
    /// that the system can wake many session processes at once. The quick looks
    /// after the shell did something may not.
    @Test func onlyTheLongGapsBetweenLooksAreGivenATolerance() {
        let tolerances = TerminalRelay.usualLookGaps.map(TerminalRelay.lookTolerance(for:))

        #expect(tolerances == [nil, nil, nil, nil, .milliseconds(200), .milliseconds(400), .milliseconds(800)])
        #expect(TerminalRelay.lookTolerance(for: .milliseconds(50)) == nil)
    }

    /// Without a shell there is nothing to look at: not after a start that found
    /// none, and not after output that a test put in for a shell it does not play.
    @Test func shellThatDoesNotRunIsNotLookedAtAgain() async throws {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(20)]))

        played.inbox.put(.shellStarted)
        played.inbox.shellPrinted(bytes("printed"))

        await waitUntil { played.outputs.count == 1 }
        try await Task.sleep(for: .milliseconds(150))

        played.inbox.close()
        await relaying.value

        #expect(played.asked.withLock { $0 } == 2)
    }

    /// The looks end with the shell, and do not go on for a tab whose shell is gone.
    @Test func shellThatEndedIsNotLookedAtAnyMore() async throws {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.milliseconds(20)]))

        played.shell.withLock { $0 = Self.atPrompt }
        played.inbox.shellPrinted(bytes("printed"))

        await waitUntil { played.asked.withLock { $0 } >= 3 }

        played.shell.withLock { $0 = nil }
        played.inbox.put(.shellExited(code: 0))

        await waitUntil { played.outputs.last == .shellExited(code: 0) }
        try await Task.sleep(for: .milliseconds(100))

        let asked = played.asked.withLock { $0 }

        try await Task.sleep(for: .milliseconds(200))

        played.inbox.close()
        await relaying.value

        #expect(played.asked.withLock { $0 } == asked)
    }

    /// A relay that ends while a look is due ends at once, and does not wait for it.
    @Test func relayThatEndsDoesNotWaitForALookThatIsDue() async {
        let played = PlayedShell()
        let relaying = played.run(TerminalRelay(lookGaps: [.seconds(60)]))

        played.shell.withLock { $0 = Self.atPrompt }
        played.inbox.shellPrinted(bytes("printed"))

        await waitUntil { played.outputs.count == 2 }

        played.inbox.close()

        // Had the relay waited, the test would not get past this for a minute.
        await relaying.value

        #expect(played.asked.withLock { $0 } == 1)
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
