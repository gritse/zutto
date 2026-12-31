//
//  SessionServerWatchersTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Watchers of a session (`WireFeature.watch`), and the line a session types into a
/// shell it started by itself: one server, its window and watchers over pipes in
/// memory, with the test as the shell, as in `SessionServerWindowsTests`.
@Suite(.serialized)
@MainActor
struct SessionServerWatchersTests {
    private struct Hosted {
        let server: SessionServer
        let session: RelaySession
        let inbox: RelayInbox
        let shell: FakeShell
        let events: Collected<SessionServerEvent>
    }

    private struct Peer {
        let peer: WirePeer
        let serving: Task<Void, Never>
    }

    private let report = "\u{1B}]7501;state=working:app=test\u{07}"
    private let working = RelayProgramStatus(id: "", state: .working, app: "test")
    private let doneReport = "\u{1B}]7501;state=done:app=test\u{07}"

    /// A shell at its prompt: its own group has the terminal.
    private nonisolated static let atPrompt = ShellProcesses(shell: 500, foreground: 500)

    private func host(
        processes: ShellProcesses? = atPrompt,
        titleSettle: Duration = .milliseconds(200),
        titleInterval: Duration = .seconds(1),
        directoryInterval: Duration = .milliseconds(100),
        helloTime: Duration = .seconds(5),
        typingLastChance: Duration = .seconds(5),
        wallClock: @escaping @Sendable () -> Int? = { nil }
    ) -> Hosted {
        let inbox = RelayInbox()
        let shell = FakeShell(processes: processes)
        let session = RelaySession(inbox: inbox, shell: shell, wallClock: wallClock)
        let events = Collected<SessionServerEvent>()

        let server = SessionServer(
            session: session,
            host: .sample,
            titleSettle: titleSettle,
            titleInterval: titleInterval,
            directoryInterval: directoryInterval,
            helloTime: helloTime,
            typingLastChance: typingLastChance
        ) { event in
            events.add(event)
        }

        Task {
            await server.run()
        }

        return Hosted(server: server, session: session, inbox: inbox, shell: shell, events: events)
    }

    private func connect(to hosted: Hosted) -> Peer {
        let (peerEnd, sessionEnd) = MemoryPipeEnd.pair()

        let serving = Task {
            await hosted.server.serve(sessionEnd)
        }

        return Peer(peer: WirePeer(peerEnd), serving: serving)
    }

    private func greet(_ hosted: Hosted, hello: WireHello = .current) async -> Peer {
        let peer = connect(to: hosted)

        peer.peer.send(.hello(hello))

        await waitUntil { peer.peer.frameCount >= 2 }

        return peer
    }

    /// What the shell printed, on a thread, as a shell does.
    private func print(_ text: String, into inbox: RelayInbox) {
        let bytes = Array(text.utf8)

        Thread.detachNewThread {
            inbox.shellPrinted(bytes)
        }
    }

    private func events(of peer: Peer, count: Int) async throws -> [SessionEvent] {
        await waitUntil { ((try? peer.peer.events().count) ?? 0) >= count }

        return try peer.peer.events()
    }

    /// A watcher replaces no window: the window goes on, and the watcher is told
    /// what the program reports, that a window is there, the title, once it has held
    /// a moment, and the shell's end, nothing else.
    @Test func watcherReplacesNoWindowAndHearsTheStatusTitleAndEnd() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)
        let watcher = await greet(hosted, hello: .watcher)

        print("text\u{1B}]0;build\u{07}" + report, into: hosted.inbox)

        _ = try await events(of: watcher, count: 5)

        hosted.inbox.put(.shellExited(code: 0))

        let heard = try await events(of: watcher, count: 6)

        #expect(
            Array(heard.prefix(6)) == [
                .hello(.session),
                .output(.programStatusChanged([])),
                .window("window-1"),
                .output(.programStatusChanged([working])),
                .output(.titleChanged("build")),
                .output(.shellExited(code: 0)),
            ]
        )

        #expect(!window.peer.hasEnded)
        #expect(try !window.peer.events().contains(.closed(.replacedByAnotherWindow)))
        #expect(hosted.events.all == [.windowConnected, .shellEnded])

        window.peer.send(.close)
        watcher.peer.send(.close)

        await window.serving.value
        await watcher.serving.value
    }

    /// A watcher that comes later is told what is so now, first.
    @Test func watcherIsToldWhatIsSoWhenItComes() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        print(report + "\u{1B}]0;vim\u{07}", into: hosted.inbox)

        for _ in 0..<500 where await hosted.server.title != "vim" {
            try await Task.sleep(for: .milliseconds(10))
        }

        let watcher = connect(to: hosted)

        watcher.peer.send(.hello(.watcher))

        let heard = try await events(of: watcher, count: 4)

        #expect(heard == [.hello(.session), .output(.programStatusChanged([working])), .window(""), .output(.titleChanged("vim"))])
        #expect(hosted.events.all.isEmpty)

        watcher.peer.close()

        await watcher.serving.value
    }

    // MARK: When a state began

    /// A watcher is told when each state of a record began, by the session's clock
    /// at the report that changed it; the same state again is told again, as every
    /// report is, with the times it had; and a watcher that comes once the first is
    /// gone, as a later agent's does, is told the same times.
    @Test func watcherIsToldWhenEachStateBeganAndALaterOneTheSameTimes() async throws {
        let clock = FakeWallClock(1000)
        let hosted = host(wallClock: clock.read)

        defer {
            hosted.session.close()
        }

        let first = await greet(hosted, hello: .watcher)

        print(report, into: hosted.inbox)

        var heard = try await events(of: first, count: 4)

        #expect(heard.last == .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .working, app: "test", entered: [.working: 1000]),
        ])))

        let done = RelayProgramStatus(id: "", state: .done, app: "test", entered: [.working: 1000, .done: 2000])

        clock.set(2000)
        print(doneReport, into: hosted.inbox)
        heard = try await events(of: first, count: 5)

        #expect(heard.last == .output(.programStatusChanged([done])))

        clock.set(3000)
        print(doneReport, into: hosted.inbox)
        heard = try await events(of: first, count: 6)

        #expect(heard.last == .output(.programStatusChanged([done])))

        first.peer.close()
        await first.serving.value

        clock.set(4000)

        let second = await greet(hosted, hello: .watcher)

        heard = try await events(of: second, count: 3)

        #expect(heard == [.hello(.session), .output(.programStatusChanged([done])), .window("")])

        second.peer.close()
        await second.serving.value
    }

    /// One read of the shell's output can hold several reports, and the watchers
    /// are told once, the last list: a state the program went into and left again
    /// within that read has its time all the same, and the state it went back to has
    /// the moment of that read, not the one from before.
    @Test func stateEnteredAndLeftWithinOneReadIsToldWithItsTime() async throws {
        let clock = FakeWallClock(1000)
        let hosted = host(wallClock: clock.read)

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)

        print(report, into: hosted.inbox)
        _ = try await events(of: watcher, count: 4)

        clock.set(2000)
        print(doneReport + report, into: hosted.inbox)

        // A title after it, in a read of its own: what comes before it is all the
        // read with the two reports told.
        _ = try await events(of: watcher, count: 5)
        print("\u{1B}]0;after\u{07}", into: hosted.inbox)

        let heard = try await events(of: watcher, count: 6)

        #expect(Array(heard.suffix(3)) == [
            .output(.programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test", entered: [.working: 1000])])),
            .output(.programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test", entered: [.working: 2000, .done: 2000])])),
            .output(.titleChanged("after")),
        ])

        watcher.peer.close()
        await watcher.serving.value
    }

    /// What the window has dropped is gone with its times, and what the program
    /// reports after it begins anew. The shell's end drops what only a running
    /// program keeps up, and a record that stays keeps its times.
    @Test func recordsDroppedByTheWindowOrAtTheShellsEndGoWithTheirTimesAndTheOthersKeepTheirs() async throws {
        let clock = FakeWallClock(1000)
        let hosted = host(wallClock: clock.read)

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)
        let watcher = await greet(hosted, hello: .watcher)

        print(report, into: hosted.inbox)
        _ = try await events(of: watcher, count: 4)

        clock.set(2000)
        window.peer.send(.clearProgramStatus)

        var heard = try await events(of: watcher, count: 5)

        #expect(heard.last == .output(.programStatusChanged([])))

        let done = RelayProgramStatus(id: "", state: .done, app: "test", entered: [.done: 2000])

        print(doneReport + "\u{1B}]7501;state=working:id=task/1:app=test\u{07}", into: hosted.inbox)
        heard = try await events(of: watcher, count: 6)

        #expect(heard.last == .output(.programStatusChanged([
            done,
            RelayProgramStatus(id: "task/1", state: .working, app: "test", entered: [.working: 2000]),
        ])))

        clock.set(3000)
        hosted.inbox.put(.shellExited(code: 0))
        heard = try await events(of: watcher, count: 8)

        #expect(heard.suffix(2).contains(.output(.shellExited(code: 0))))
        #expect(heard.suffix(2).contains(.output(.programStatusChanged([done]))))

        window.peer.send(.close)
        watcher.peer.close()

        await window.serving.value
        await watcher.serving.value
    }

    /// A session whose clock cannot say the moment tells its watchers the records
    /// without a time, and goes on telling them.
    @Test func watcherOfASessionWhoseClockSaysNoMomentIsToldNoTimes() async throws {
        let hosted = host(wallClock: { nil })

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)

        print(report, into: hosted.inbox)
        _ = try await events(of: watcher, count: 4)
        print(doneReport, into: hosted.inbox)

        let heard = try await events(of: watcher, count: 5)

        #expect(heard.suffix(2) == [
            .output(.programStatusChanged([working])),
            .output(.programStatusChanged([RelayProgramStatus(id: "", state: .done, app: "test")])),
        ])

        watcher.peer.close()
        await watcher.serving.value
    }

    /// Only a watcher is told the times: the window's own stream has the records as
    /// the terminal read them, and so has the paint it gets when it attaches.
    @Test func windowsStreamAndItsPaintSayNoTimes() async throws {
        let clock = FakeWallClock(1000)
        let hosted = host(wallClock: clock.read)

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)
        let watcher = await greet(hosted, hello: .watcher)

        print(report, into: hosted.inbox)

        let heard = try await events(of: watcher, count: 4)

        #expect(heard.last == .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .working, app: "test", entered: [.working: 1000]),
        ])))

        window.peer.send(.detach)
        window.peer.send(.attach)

        await waitUntil { ((try? window.peer.events()) ?? []).contains { self.paint(in: $0) != nil } }

        let told = try window.peer.events()

        #expect(told.contains(.output(.programStatusChanged([working]))))
        #expect(told.compactMap(paint(in:)).last?.programStatus == [working])
        #expect(!window.peer.frames.contains { String(decoding: $0.payload, as: UTF8.self).contains("entered") })

        window.peer.send(.close)
        watcher.peer.close()

        await window.serving.value
        await watcher.serving.value
    }

    private nonisolated func paint(in event: SessionEvent) -> RelayPaint? {
        guard case .output(.painted(let paint)) = event else {
            return nil
        }

        return paint
    }

    /// A window replaces the one before when it says `hello`, not when it connects.
    @Test func windowReplacesTheOneBeforeAtItsHello() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let first = await greet(hosted)
        let second = connect(to: hosted)

        await waitUntil { second.peer.frameCount == 1 }

        #expect(!first.peer.hasEnded)

        second.peer.send(.hello(.current))

        await first.serving.value
        await waitUntil { first.peer.hasEnded }

        #expect(try first.peer.events().last == .closed(.replacedByAnotherWindow))

        second.peer.close()

        await second.serving.value
    }

    private func windows(_ events: [SessionEvent]) -> [SessionEvent] {
        events.filter { if case .window = $0 { true } else { false } }
    }

    /// A watcher is told whose window is there whenever one comes, also in another's
    /// place, and when the one there goes with none in its place; a window that names
    /// no Zutto is named after its connection.
    @Test func watcherIsToldWhoseWindowComesAndGoes() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)
        let first = await greet(hosted)
        let second = await greet(hosted, hello: .current.naming(zutto: "H", keepingOthers: false))

        await first.serving.value

        second.peer.send(.close)
        await second.serving.value

        let heard = try await events(of: watcher, count: 6)

        #expect(windows(heard) == [.window(""), .window("window-2"), .window("H"), .window("")])

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A window that keeps others' is refused, as replaced, while another Zutto's
    /// window shows the session, or one that named none, and that window stays; it
    /// replaces its own Zutto's, which a lost connection may have left there. One
    /// that does not keep others', the person's Take Back, replaces any.
    @Test func windowThatKeepsOthersIsRefusedWhileAnotherZuttosWindowIsThere() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)
        let first = await greet(hosted, hello: .current.naming(zutto: "A", keepingOthers: false))

        let refused = connect(to: hosted)

        refused.peer.send(.hello(.current.naming(zutto: "B", keepingOthers: true)))
        await refused.serving.value
        await waitUntil { refused.peer.hasEnded }

        #expect(try refused.peer.events().last == .closed(.shownByAnotherZutto))
        #expect(WireClose.shownByAnotherZutto.reason == WireClose.replaced)
        #expect(!first.peer.hasEnded)

        // Its own Zutto's window: replaced.
        let own = await greet(hosted, hello: .current.naming(zutto: "A", keepingOthers: true))

        await first.serving.value

        // The person's Take Back: replaces another's.
        let takeBack = await greet(hosted, hello: .current.naming(zutto: "B", keepingOthers: false))

        await own.serving.value

        let heard = try await events(of: watcher, count: 6)

        #expect(windows(heard) == [.window(""), .window("A"), .window("A"), .window("B")])

        takeBack.peer.send(.close)
        await takeBack.serving.value
        watcher.peer.close()
        await watcher.serving.value
    }

    /// A window that names no Zutto, or an empty or too long name, is named after
    /// its connection, and a window that keeps others' does not take its place.
    @Test func windowWithoutAUsableNameIsAnotherZuttosToOneThatKeepsOthers() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)
        let tooLong = String(repeating: "x", count: WireHello.zuttoBytes + 1)
        let first = await greet(hosted, hello: .current.naming(zutto: "", keepingOthers: false))
        let second = await greet(hosted, hello: .current.naming(zutto: tooLong, keepingOthers: false))

        await first.serving.value

        let refused = connect(to: hosted)

        refused.peer.send(.hello(.current.naming(zutto: "B", keepingOthers: true)))
        await refused.serving.value
        await waitUntil { refused.peer.hasEnded }

        let heard = try await events(of: watcher, count: 5)

        #expect(windows(heard) == [.window(""), .window("window-2"), .window("window-3")])
        #expect(try refused.peer.events().last == .closed(.shownByAnotherZutto))

        second.peer.send(.close)
        await second.serving.value
        watcher.peer.close()
        await watcher.serving.value
    }

    /// A window ended from outside, as the session's end does when its process is
    /// told to end (`SessionProcess+Ending`), leaves no window: the watcher is told so.
    @Test func watcherIsToldNoWindowWhenTheConnectionIsEndedFromOutside() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)
        let window = await greet(hosted, hello: .current.naming(zutto: "H", keepingOthers: false))

        await hosted.server.endConnection(.sessionTerminated)
        await window.serving.value

        let heard = try await events(of: watcher, count: 5)

        #expect(windows(heard) == [.window(""), .window("H"), .window("")])

        watcher.peer.close()

        await watcher.serving.value
    }

    /// The line a session is handed is typed once the shell went quiet after
    /// printing its prompt, once.
    @Test func lineIsTypedOnceTheShellShowedItsPrompt() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample, typing: "claude --resume 5d6e")

        print("me@mac ~ % ", into: hosted.inbox)

        let typed = FakeShell.Call.write(Array("claude --resume 5d6e\r".utf8))

        await waitUntil { hosted.shell.calls.contains(typed) }

        print("more", into: hosted.inbox)

        try await Task.sleep(for: .milliseconds(600))

        #expect(hosted.shell.calls.count { $0 == typed } == 1)
    }

    /// A shell that ended is typed nothing.
    @Test func shellThatEndedIsTypedNothing() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample, typing: "claude")

        print("bye", into: hosted.inbox)
        hosted.inbox.put(.shellExited(code: 0))

        try await Task.sleep(for: .milliseconds(600))

        #expect(!hosted.shell.calls.contains { if case .write = $0 { true } else { false } })
    }

    /// A program that took the terminal is never typed into: at the last chance the
    /// line is given up.
    @Test func lineIsNotTypedWhileAProgramHasTheTerminal() async throws {
        let hosted = host(processes: ShellProcesses(shell: 500, foreground: 612), typingLastChance: .milliseconds(800))

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample, typing: "claude --resume 5d6e")

        print("a program of the start-up files", into: hosted.inbox)

        try await Task.sleep(for: .milliseconds(1500))

        #expect(!hosted.shell.calls.contains { if case .write = $0 { true } else { false } })
        #expect(await hosted.server.typing == nil)
    }

    /// A shell that prints nothing is typed the line at the last chance.
    @Test func quietShellIsTypedTheLineAtTheLastChance() async throws {
        let hosted = host(typingLastChance: .milliseconds(500))

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample, typing: "claude")

        let typed = FakeShell.Call.write(Array("claude\r".utf8))

        await waitUntil { hosted.shell.calls.contains(typed) }

        #expect(hosted.shell.calls.contains(typed))
    }

    /// A shell the session started by itself has no window's terminal to answer, so the
    /// headless terminal answers an image query and the question behind it, in order.
    @Test func questionsOfAShellStartedWithoutAWindowAreAnsweredHereInOrder() async {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample)

        print("\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\\u{1B}[c", into: hosted.inbox)

        let answered = FakeShell.Call.write(Array("\u{1B}_Gi=31;OK\u{1B}\\\u{1B}[?65;4;1;2;6;21;22;17;28c".utf8))

        await waitUntil { hosted.shell.calls.contains { if case .write = $0 { true } else { false } } }

        #expect(hosted.shell.calls.filter { if case .write = $0 { true } else { false } } == [answered])
    }

    // MARK: Titles

    /// The titles a watcher was told, in order.
    private func titles(toldTo peer: Peer) throws -> [String] {
        try peer.peer.events().compactMap { event -> String? in
            if case .output(.titleChanged(let title)) = event { title } else { nil }
        }
    }

    /// What the shell printed, piece after piece in this order, on one thread, as one
    /// shell prints.
    private func print(inOrder texts: [String], into inbox: RelayInbox) {
        let pieces = texts.map { Array($0.utf8) }

        Thread.detachNewThread {
            for piece in pieces {
                inbox.shellPrinted(piece)
            }
        }
    }

    /// A session at a prompt, whose title is none, with a watcher that was told so
    /// as it came.
    private func watchedAtAPrompt(_ hosted: Hosted) async throws -> Peer {
        print("\u{1B}]2;\u{07}> ", into: hosted.inbox)

        for _ in 0..<1000 where await hosted.server.title != "" {
            try await Task.sleep(for: .milliseconds(10))
        }

        let watcher = connect(to: hosted)

        watcher.peer.send(.hello(.watcher))

        _ = try await events(of: watcher, count: 4)

        return watcher
    }

    /// A shell with Zutto's script sets a title as each command starts and takes it
    /// down at the prompt. The name of a command that is over before it held a
    /// moment is told to no watcher: the title is back at the one they have, and
    /// nothing waits to be told. The moment is longer than the test, and a status
    /// printed after the command says when all of it was read, so that how fast the
    /// machine is decides nothing.
    @Test func nameOfACommandThatIsOverWithinAMomentIsToldToNoWatcher() async throws {
        let hosted = host(titleSettle: .seconds(3600), titleInterval: .seconds(7200))

        defer {
            hosted.session.close()
        }

        let watcher = try await watchedAtAPrompt(hosted)

        print(inOrder: ["\u{1B}]2;ls\u{07}", "one two\r\n" + Self.signal + "\u{1B}]2;\u{07}> ", report], into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? watcher.peer.events().contains(.output(.programStatusChanged([working])))) == true }

        #expect(try watcher.peer.events().contains(.output(.programStatusChanged([working]))))
        #expect(try titles(toldTo: watcher) == [""])
        #expect(await hosted.server.titleSettling == nil)

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A title that holds is told, once: the same one set again, as a prompt's at
    /// every prompt, is not told again. And the folder is asked for before a name
    /// is taken down: a watcher hears that the shell may be elsewhere before the
    /// title that came with it.
    @Test func titleThatHoldsIsToldOnceAndTakenDownAfterTheFolderWasAskedFor() async throws {
        let hosted = host(titleSettle: .milliseconds(50))

        defer {
            hosted.session.close()
        }

        let watcher = try await watchedAtAPrompt(hosted)

        print("\u{1B}]2;sleep 5\u{07}", into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? titles(toldTo: watcher)) == ["", "sleep 5"] }

        print(inOrder: ["\u{1B}]2;sleep 5\u{07}", Self.signal + "\u{1B}]2;\u{07}> "], into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? titles(toldTo: watcher))?.last == "" && (try? titles(toldTo: watcher))?.count == 3 }

        #expect(try titles(toldTo: watcher) == ["", "sleep 5", ""])
        #expect(try Array(watcher.peer.events().suffix(2)) == [.output(.directoryReported), .output(.titleChanged(""))])

        // The prompt's title again, at the next prompt: nothing to tell.
        print(inOrder: ["\u{1B}]2;\u{07}> ", report], into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? watcher.peer.events().contains(.output(.programStatusChanged([working])))) == true }

        #expect(try titles(toldTo: watcher) == ["", "sleep 5", ""])
        #expect(await hosted.server.titleSettling == nil)

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A title that comes with what a program reports of itself is the program's:
    /// it is told with the status, at once, and does not wait to have held. The
    /// while is longer than the test.
    @Test func titleThatComesWithAProgramsStatusIsToldAtOnce() async throws {
        let hosted = host(titleSettle: .seconds(3600), titleInterval: .seconds(7200))

        defer {
            hosted.session.close()
        }

        let watcher = try await watchedAtAPrompt(hosted)

        print(inOrder: ["\u{1B}]2;✳ fix the build\u{07}", report], into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? titles(toldTo: watcher))?.count == 2 }

        #expect(try titles(toldTo: watcher) == ["", "✳ fix the build"])
        #expect(try Array(watcher.peer.events().suffix(2)) == [.output(.programStatusChanged([working])), .output(.titleChanged("✳ fix the build"))])
        #expect(await hosted.server.titleSettling == nil)

        watcher.peer.close()

        await watcher.serving.value
    }

    /// Titles that follow each other without any of them holding, here none for the
    /// test's time, are told to a watcher in their order, none twice, and the last
    /// one arrives. Which of those before it are told depends on how they fall into
    /// the interval, and is not held here; nor is when each is told.
    @Test func titlesThatFollowEachOtherAreToldInOrderAndTheLastOneArrives() async throws {
        let hosted = host(titleSettle: .seconds(3600), titleInterval: .milliseconds(200))

        defer {
            hosted.session.close()
        }

        let watcher = try await watchedAtAPrompt(hosted)
        let turning = ["one", "two", "three", "four"]

        print(inOrder: turning.map { "\u{1B}]2;\($0)\u{07}" }, into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? titles(toldTo: watcher))?.last == "four" }

        let told = try Array(titles(toldTo: watcher).dropFirst())

        #expect(told.last == "four")
        #expect(told == turning.filter(told.contains))

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A watcher that connects is told the title of that moment, also one that has
    /// not held yet, and then what it settles to: each watcher only what it does not
    /// have. One that was there before is never told the same title twice.
    @Test func watcherThatComesWhileATitleHasNotHeldIsToldItAndWhatFollows() async throws {
        let hosted = host(titleSettle: .milliseconds(50))

        defer {
            hosted.session.close()
        }

        let first = try await watchedAtAPrompt(hosted)

        print("\u{1B}]2;ls\u{07}", into: hosted.inbox)

        for _ in 0..<1000 where await hosted.server.title != "ls" {
            try await Task.sleep(for: .milliseconds(10))
        }

        let second = connect(to: hosted)

        second.peer.send(.hello(.watcher))

        let heard = try await events(of: second, count: 4)

        #expect(heard.last == .output(.titleChanged("ls")))

        print("\u{1B}]2;\u{07}> ", into: hosted.inbox)

        await waitUntil(timeout: .seconds(60)) { (try? titles(toldTo: second)) == ["ls", ""] }

        #expect(try titles(toldTo: second) == ["ls", ""])

        let toldFirst = try titles(toldTo: first)

        #expect(toldFirst.last == "")
        #expect(zip(toldFirst, toldFirst.dropFirst()).allSatisfy { $0 != $1 })

        first.peer.close()
        second.peer.close()

        await first.serving.value
        await second.serving.value
    }

    // MARK: Where the shell is

    /// The signal of a shell's script at a prompt, as it travels.
    private static let signal = String(decoding: PromptSignal.bytes, as: UTF8.self)

    /// How often an event says that the shell may be in another folder.
    private func directoryReports(to peer: Peer) throws -> Int {
        try peer.peer.events().filter { $0 == .output(.directoryReported) }.count
    }

    /// A watcher is told that the shell may be in another folder, also while no
    /// window is there, and before the title that the same output took down: the
    /// agent looks where the shell is before anyone shows the folder in the title's
    /// place.
    @Test func watcherHearsThatTheShellMayBeElsewhereBeforeTheTitleThatCameWithIt() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)

        print("\r\n" + Self.signal + "\u{1B}]2;\u{07}> ", into: hosted.inbox)

        let heard = try await events(of: watcher, count: 5)

        #expect(heard == [
            .hello(.session),
            .output(.programStatusChanged([])),
            .window(""),
            .output(.directoryReported),
            .output(.titleChanged("")),
        ])

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A window is told nothing of it: it gets the bytes, which its own terminal
    /// passes over, and the title, and has the folder from its agent.
    @Test func windowIsNotToldThatTheShellMayBeElsewhere() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)
        let watcher = await greet(hosted, hello: .watcher)

        print(Self.signal + "\u{1B}]7;file://host/tmp\u{07}\u{1B}]2;after\u{07}", into: hosted.inbox)

        await waitUntil { (try? window.peer.events().contains(.output(.titleChanged("after")))) == true }
        await waitUntil { (try? directoryReports(to: watcher)) == 1 }

        #expect(try window.peer.events().contains(.output(.titleChanged("after"))))
        #expect(try directoryReports(to: window) == 0)
        #expect(try directoryReports(to: watcher) == 1)

        window.peer.send(.close)
        watcher.peer.send(.close)

        await window.serving.value
        await watcher.serving.value
    }

    /// A program that floods the terminal with reports has the agent look at its
    /// shell seldom: the first is told at once, and of everything that follows
    /// within the interval nothing is told while it lasts. The interval is longer
    /// than the test, and a title printed after the flood says when all of it was
    /// read, so that how fast the machine is decides nothing.
    @Test func floodOfReportsWithinTheIntervalIsToldOnce() async throws {
        let hosted = host(directoryInterval: .seconds(3600))

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)

        print(Self.signal, into: hosted.inbox)

        await waitUntil { (try? directoryReports(to: watcher)) == 1 }

        #expect(try directoryReports(to: watcher) == 1)

        let flood = Array((Self.signal + "\u{1B}]7;file://host/tmp\u{07}").utf8)
        let after = Array("\u{1B}]2;after the flood\u{07}".utf8)
        let inbox = hosted.inbox

        // One after the other, as one shell prints them.
        Thread.detachNewThread {
            for _ in 0..<20 {
                inbox.shellPrinted(flood)
            }

            inbox.shellPrinted(after)
        }

        await waitUntil(timeout: .seconds(60)) { (try? watcher.peer.events().contains(.output(.titleChanged("after the flood")))) == true }

        #expect(try watcher.peer.events().contains(.output(.titleChanged("after the flood"))))
        #expect(try directoryReports(to: watcher) == 1)

        watcher.peer.close()

        await watcher.serving.value
    }

    /// What is said after the first is not lost: it is told once more, at the
    /// interval's end when it came within it, and no further time for it; after
    /// that the next one is told again. Whether the second came within the
    /// interval or, on a slow machine, after it, it is told once either way.
    @Test func reportAfterTheFirstIsToldOnceMore() async throws {
        let hosted = host(directoryInterval: .milliseconds(300))

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)

        print(Self.signal, into: hosted.inbox)

        await waitUntil { (try? directoryReports(to: watcher)) == 1 }

        print(Self.signal, into: hosted.inbox)

        await waitUntil { (try? directoryReports(to: watcher)) == 2 }

        // Longer than the interval: nothing more is told for the two.
        try await Task.sleep(for: .milliseconds(900))

        #expect(try directoryReports(to: watcher) == 2)

        print(Self.signal, into: hosted.inbox)

        await waitUntil { (try? directoryReports(to: watcher)) == 3 }

        #expect(try directoryReports(to: watcher) == 3)

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A connection that does not say `hello` in time is ended.
    @Test func connectionThatSaysNoHelloInTimeIsEnded() async throws {
        let hosted = host(helloTime: .milliseconds(300))

        defer {
            hosted.session.close()
        }

        let silent = connect(to: hosted)

        await silent.serving.value
        await waitUntil { silent.peer.hasEnded }

        #expect(try silent.peer.events().last == .closed(WireClose(.helloExpected)))
    }

    /// A watcher that reads nothing holds nobody up: the window is served all the
    /// same.
    @Test func watcherThatReadsNothingHoldsTheWindowNotUp() async throws {
        let hosted = host(titleInterval: .milliseconds(10))

        defer {
            hosted.session.close()
        }

        // The watcher's end of the socket says hello and is never read.
        let (deaf, other) = DescriptorPipes.socketPair()
        let sessionEnd = try #require(DescriptorTransport(socket: other))

        defer {
            close(deaf)
        }

        let serving = Task {
            await hosted.server.serve(sessionEnd)
        }

        DescriptorPipes.write(WireFrame.encoded(WindowRequest.hello(.watcher).frames), to: deaf)

        let window = await greet(hosted)

        for index in 0..<200 {
            print("\u{1B}]0;title \(index)\u{07}line \(index)\r\n", into: hosted.inbox)
        }

        await waitUntil(timeout: .seconds(10)) {
            ((try? window.peer.events()) ?? []).contains { event in
                if case .output(.shellPrinted(let bytes, _)) = event { String(decoding: bytes, as: UTF8.self).contains("line 199") } else { false }
            }
        }

        #expect(try window.peer.events().contains { event in
            if case .output(.shellPrinted(let bytes, _)) = event { String(decoding: bytes, as: UTF8.self).contains("line 199") } else { false }
        })

        window.peer.close()
        sessionEnd.close()

        await window.serving.value
        await serving.value
    }
}
